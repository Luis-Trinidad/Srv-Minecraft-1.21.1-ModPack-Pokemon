# Auditoria de Seguridad - Minecraft Docker Server

## Fecha: 2024-01-15
## Servidor: maztech-cobblemon-1.21
## Auditor: OpenCode Security Audit

---

## 1. Tabla de Issues Priorizada

| # | Issue | Severidad | CVSS Est. | Impacto | Mitigacion Inmediata |
|---|-------|-----------|-----------|---------|---------------------|
| 1 | **SECRET_KEY hardcodeada en docker-compose.yml** | **CRITICO** | 9.1 | Acceso no autorizado al tunnel Playit; exposicion de credenciales en repositorio Git | Mover a `.env` + `.gitignore`; rotar inmediatamente |
| 2 | **DEBUG: "true" en produccion** | **CRITICO** | 8.2 | Filtracion de informacion sensible en logs (paths internos, versiones, potencialmente credenciales) | `DEBUG: "false"` |
| 3 | **Puerto 25565 expuesto publicamente con Playit activo** | **ALTO** | 7.5 | Doble exposicion innecesaria; superficie de ataque adicional; bypass del tunnel | Eliminar `ports:` del servicio mc-server si se usa Playit exclusivamente |
| 4 | **Volumen compartido ./data entre mc-server y playit** | **ALTO** | 7.1 | Violacion principio minimo privilegio; si Playit se compromete, tiene acceso total al mundo y configs | Remover `volumes` de servicio playit; no compartir datos innecesariamente |
| 5 | **Sin backups automatizados** | **ALTO** | 6.8 | Perdida total irreversible por corrupcion, ransomware o error humano | Implementar cron con tar/rsync/restic cada 6h; retencion 7 dias minimo |
| 6 | **Sin firewall (UFW/iptables)** | **ALTO** | 7.0 | Acceso indiscriminado a todos los puertos; sin defensa en profundidad | UFW: deny incoming default; allow solo SSH y puertos estrictamente necesarios |
| 7 | **Sin limites de recursos (cgroups)** | **MEDIO** | 5.3 | DoS por consumo excesivo de CPU/RAM; afectacion a otros servicios del VPS | `deploy.resources.limits` en compose: max 2 CPU, 6GB RAM |
| 8 | **Sin healthchecks** | **MEDIO** | 4.8 | Sin deteccion de fallos ni auto-recuperacion; downtime prolongado no detectado | Agregar `healthcheck` con `mc-status` o `rcon-cli` |
| 9 | **MOTD revela informacion identificable** | **MEDIO** | 4.3 | Facilita reconocimiento del servidor en listas publicas; targeting dirigido | Usar MOTD generico sin nombres ni ubicaciones |
| 10 | **EULA aceptada automaticamente** | **BAJO** | 2.1 | Issue legal/compliance; violacion terminos de servicio Mojang | Documentar aceptacion manual o mantener como registro legal |
| 11 | **Sin proteccion RCON (si se habilita)** | **MEDIO** | 5.5 | RCON sin rate limiting = fuerza bruta de contrasena; acceso admin total | No exponer RCON publicamente; si es necesario, usar fail2ban + contrasena fuerte |
| 12 | **Contenedor ejecuta como root potencialmente** | **ALTO** | 6.5 | Escalacion de privilegios si se explota la aplicacion; escritura en sistema host | `user: "1000:1000"` + permisos adecuados en volumen |

---

## 2. Manejo Seguro de Secrets

### Opcion A: Docker Compose + .env (Recomendado para setups simples)

```bash
# .env (PERMISOS: chmod 600, nunca en Git)
PLAYIT_SECRET_KEY=<tu_clave_secreta_de_playit_aqui>
```

```yaml
# docker-compose.yml
services:
  playit:
    env_file:
      - .env
    environment:
      SECRET_KEY: ${PLAYIT_SECRET_KEY}
```

### Opcion B: Docker Secrets (Requiere Swarm)

```bash
# Crear secret (solo disponible en nodos manager)
echo "<tu_clave_secreta_de_playit_aqui>" | docker secret create playit_secret -
```

```yaml
services:
  playit:
    secrets:
      - playit_secret
    environment:
      SECRET_KEY_FILE: /run/secrets/playit_secret

secrets:
  playit_secret:
    external: true
```

### Opcion C: External Secret Manager (Produccion)

- HashiCorp Vault
- AWS Secrets Manager / GCP Secret Manager
- Doppler
- 1Password Secrets Automation

### Acciones Inmediatas Requeridas:

1. **ROTAR INMEDIATAMENTE** la SECRET_KEY expuesta en Git
2. Agregar `.env` a `.gitignore`
3. Remover la clave del historial Git (`git filter-repo` o BFG Repo-Cleaner)
4. Auditar accesos al tunnel Playit en el panel de control

---

## 3. Hardening del Contenedor

### Capas de Seguridad Recomendadas:

```yaml
services:
  mc-server:
    # 1. No ejecutar como root
    user: "1000:1000"
    
    # 2. Filesystem de solo lectura
    read_only: true
    
    # 3. Filesystem temporal para escrituras necesarias
    tmpfs:
      - /tmp:noexec,nosuid,size=100m
    
    # 4. Prevenir escalacion de privilegios
    security_opt:
      - no-new-privileges:true
    
    # 5. Capabilities minimas
    cap_drop:
      - ALL
    cap_add:
      - CHOWN
      - SETGID
      - SETUID
    
    # 6. Limites de recursos
    deploy:
      resources:
        limits:
          cpus: '2.0'
          memory: 6G
          pids: 200
        reservations:
          cpus: '1.0'
          memory: 4G
    
    # 7. Healthcheck
    healthcheck:
      test: ["CMD", "mc-status", "localhost", "25565"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 60s
    
    # 8. Restart policy controlada
    restart: unless-stopped
```

### Configuracion de Usuario No-Root:

```bash
# Preparar directorios con permisos correctos
sudo groupadd -g 1000 minecraft || true
sudo useradd -u 1000 -g minecraft -s /bin/false -M minecraft || true
sudo mkdir -p /opt/minecraft/data
sudo chown -R 1000:1000 /opt/minecraft/data
sudo chmod 750 /opt/minecraft/data
```

---

## 4. Estrategia de Backups

### Requisitos:

- **Frecuencia**: Cada 6 horas para mundos activos
- **Retencion**: 7 dias diarios + 4 semanales + 12 mensuales
- **Offsite**: Minimo 1 copia en ubicacion remota
- **Encriptacion**: Si se almacena en cloud
- **Testing**: Restauracion mensual de prueba

### Opcion A: Restic (Recomendado)

```bash
# Inicializar repositorio
restic init --repo /opt/minecraft/backups

# Backup script
#!/bin/bash
export RESTIC_PASSWORD_FILE=/opt/minecraft/.restic-password
restic -r /opt/minecraft/backups backup /opt/minecraft/data
restic -r /opt/minecraft/backups forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune
```

### Opcion B: Rsync + Tar (Simple)

```bash
#!/bin/bash
BACKUP_DIR="/opt/minecraft/backups"
DATA_DIR="/opt/minecraft/data"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

# Backup incremental con tar
tar czf "$BACKUP_DIR/world_$TIMESTAMP.tar.gz" -C "$DATA_DIR" .

# Cleanup: mantener solo ultimos 28 backups (7 dias * 4 backups/dia)
ls -t "$BACKUP_DIR"/world_*.tar.gz | tail -n +29 | xargs -r rm
```

### Cron:

```cron
# Minecraft backups cada 6 horas
0 */6 * * * /opt/minecraft/scripts/backup.sh >> /opt/minecraft/logs/backup.log 2>&1
```

---

## 5. Fail2ban y Rate Limiting para RCON

### Situacion Actual:

RCON no esta explicitamente habilitado en la configuracion actual (`ENABLE_RCON` no esta definido). Sin embargo, si se habilita futuramente:

### Riesgos de RCON:

- Puerto por defecto: 25575
- Sin encriptacion nativa (texto plano)
- Acceso total de administrador si se compromete
- Ataques de fuerza bruta comunes

### Recomendaciones:

1. **NO exponer RCON publicamente** nunca
2. Si es absolutamente necesario:
   - Usar tunnel SSH en lugar de exposicion directa
   - Contrasena de 32+ caracteres aleatorios
   - Fail2ban con filtro custom para logs de Minecraft

### Configuracion Fail2ban para SSH (Aplica inmediatamente):

```ini
# /etc/fail2ban/jail.local
[DEFAULT]
bantime = 3600
findtime = 600
maxretry = 3
backend = systemd

[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 3
bantime = 86400
```

### Rate Limiting con UFW (si se expone Minecraft directamente):

```bash
# Limitar conexiones al puerto 25565 (6 conexiones por minuto)
ufw limit 25565/tcp
```

---

## 6. Checklist de Seguridad Post-Implementacion

- [ ] `.env` creado con permisos 600
- [ ] `.gitignore` incluye `.env`, `data/`, `*.tar.gz`
- [ ] SECRET_KEY rotada y actualizada en Playit.gg
- [ ] Puerto 25565 NO expuesto publicamente (o firewall restrictivo)
- [ ] Volumen compartido removido de servicio playit
- [ ] DEBUG cambiado a "false"
- [ ] MOTD generico sin informacion identificable
- [ ] Usuario no-root (1000:1000) configurado
- [ ] `read_only: true` en ambos servicios
- [ ] `no-new-privileges:true` aplicado
- [ ] `cap_drop: ALL` aplicado
- [ ] Limites de recursos configurados
- [ ] Healthchecks implementados
- [ ] UFW activado y configurado
- [ ] Fail2ban activado para SSH
- [ ] Backups automatizados funcionando
- [ ] Logs de backups revisados
- [ ] Prueba de restauracion de backup realizada
- [ ] Historial Git limpiado de secrets (BFG/filter-repo)

---

## 7. Docker Compose Seguro (Referencia)

Ver archivo: `docker-compose.secure.yml`

---

## 8. Script de Hardening

Ver archivo: `scripts/hardening-setup.sh`

Ejecutar como root en VPS nuevo:
```bash
chmod +x scripts/hardening-setup.sh
sudo ./scripts/hardening-setup.sh
```

---

*Fin del Informe*
