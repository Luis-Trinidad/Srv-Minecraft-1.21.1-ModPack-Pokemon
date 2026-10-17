# 🚀 Guía Completa de Migración: Minecraft Docker (Mac Local → VPS Linux)

## 📋 Índice

1. [Preparación del VPS](#1-preparar-vps)
2. [Transferencia de Archivos](#2-transferir-archivos)
3. [Migración de Configuración](#3-migrar-configuración)
4. [Variables de Entorno](#4-variables-de-entorno)
5. [Primer Arranque](#5-primer-arranque-en-vps)
6. [DNS y Dominio](#6-dns-y-dominio)
7. [Monitoreo](#7-monitoreo)
8. [Plan de Rollback](#8-rollback-plan)
9. [Checklist Post-Migración](#9-checklist-de-verificación)
10. [Estimación de Tiempos](#10-estimación-de-tiempos)

---

## 1. Preparar VPS

### 1.1 Requisitos del VPS

| Especificación | Mínimo | Recomendado | Óptimo |
|---------------|---------|-------------|---------|
| CPU | 4 cores | 6 cores | 8+ cores |
| RAM | 6 GB | 12 GB | 16+ GB |
| Disco | 50 GB SSD | 100 GB SSD | 200+ GB SSD |
| Red | 100 Mbps | 1 Gbps | 1 Gbps+ |
| OS | Ubuntu 22.04 | Ubuntu 24.04 LTS | Ubuntu 24.04 LTS |

### 1.2 Instalar Dependencias

```bash
# Conectarse al VPS
ssh root@tu-vps-ip

# Actualizar sistema
apt update && apt upgrade -y

# Instalar herramientas esenciales
apt install -y curl wget rsync htop iotop ncdu ufw fail2ban

# Instalar Docker (si no está instalado)
curl -fsSL https://get.docker.com | sh
usermod -aG docker $USER

# Verificar instalación
docker --version
docker compose version
```

### 1.3 Configurar Firewall

```bash
# Configurar UFW (Uncomplicated Firewall)
ufw default deny incoming
ufw default allow outgoing

# Permitir SSH (cambiar puerto si usas uno diferente)
ufw allow 22/tcp

# Permitir Minecraft
ufw allow 25565/tcp
ufw allow 25565/udp

# NO exponer RCON públicamente (solo local)
# ufw allow 25575/tcp  # ❌ NO HACER ESTO

# Habilitar firewall
ufw enable

# Verificar estado
ufw status verbose
```

### 1.4 Configurar Usuario Dedicado (Recomendado)

```bash
# Crear usuario para Minecraft
useradd -m -s /bin/bash minecraft
usermod -aG docker minecraft

# Configurar directorio
mkdir -p /opt/minecraft-server
chown minecraft:minecraft /opt/minecraft-server

# Opcional: configurar acceso SSH para usuario minecraft
# Copiar tu clave SSH:
# ssh-copy-id -i ~/.ssh/id_rsa.pub minecraft@tu-vps-ip
```

### 1.5 Optimizar Sistema para Minecraft

```bash
# Aumentar límites de archivos abiertos
cat >> /etc/security/limits.conf << EOF
minecraft soft nofile 65536
minecraft hard nofile 65536
EOF

# Optimizar kernel para networking
cat >> /etc/sysctl.conf << EOF
# Optimizaciones para servidor de juegos
net.core.rmem_max = 134217728
net.core.wmem_max = 134217728
net.ipv4.tcp_rmem = 4096 87380 134217728
net.ipv4.tcp_wmem = 4096 65536 134217728
net.ipv4.tcp_congestion_control = bbr
EOF

sysctl -p
```

**⏱️ Tiempo estimado: 15-30 minutos**

---

## 2. Transferir Archivos

### 2.1 Backup Local (OBLIGATORIO)

```bash
# En tu Mac local
cd ~/minecraft-server

# Hacer ejecutable y ejecutar backup
chmod +x backup-local.sh
./backup-local.sh
```

Esto crea:
- `backups/minecraft-backup-YYYYMMDD_HHMMSS.tar.gz`
- `backups/minecraft-backup-YYYYMMDD_HHMMSS.sha256`

### 2.2 Métodos de Transferencia

#### Opción A: Rsync (Recomendado para datos grandes)

```bash
# Desde tu Mac
rsync -avz --progress \
  --exclude='*.log' \
  --exclude='logs/' \
  --exclude='debug/' \
  --exclude='crash-reports/' \
  --exclude='.cache/' \
  -e "ssh -p 22" \
  ./data/ \
  root@tu-vps-ip:/opt/minecraft-server/data/
```

**Ventajas:**
- Reanudable si se corta la conexión
- Solo transfiere cambios (incremental)
- Comprime durante transferencia
- Preserva permisos y timestamps

#### Opción B: SCP (Para archivos pequeños)

```bash
# Archivos de configuración
scp -P 22 docker-compose.vps.yml .env root@tu-vps-ip:/opt/minecraft-server/
```

#### Opción C: Transferencia Intermedia (Cloud)

Si la conexión es inestable:

```bash
# Subir a almacenamiento intermedio
# Ejemplo con Google Drive (usando rclone)
rclone copy ./data remote:backup-minecraft

# Descargar en VPS
rclone copy remote:backup-minecraft /opt/minecraft-server/data
```

### 2.3 Verificar Transferencia

```bash
# En el VPS
cd /opt/minecraft-server

# Verificar tamaño
du -sh data/

# Verificar integridad (comparar con local)
find data/ -type f -exec md5sum {} \; | sort > vps-checksums.txt
```

**⏱️ Tiempo estimado: 30 minutos - 2 horas (depende de tamaño y velocidad)**

---

## 3. Migrar Configuración

### 3.1 Diferencias Clave: Local vs VPS

| Aspecto | Mac Local | VPS Linux |
|---------|-----------|-----------|
| Red | Playit Tunnel | IP Pública directa |
| Rendimiento JVM | Sin Aikar flags | Con Aikar flags |
| Volumes | Bind mount `./data` | Docker volume `mc-data` |
| RCON | Opcional | **Obligatorio** (gestión remota) |
| Backups | Manuales | Automáticos |
| Reinicio | Manual | `unless-stopped` |

### 3.2 Archivos a Modificar

#### docker-compose.vps.yml

Ya creado en este repositorio. Diferencias principales:

```yaml
# VPS: Sin túnel Playit (el VPS tiene IP pública)
# ❌ Eliminado: servicio playit

# VPS: Healthcheck para monitoreo
healthcheck:
  test: mc-health
  interval: 30s

# VPS: Límites de recursos
deploy:
  resources:
    limits:
      memory: 5G

# VPS: Docker volume (mejor I/O que bind mount)
volumes:
  mc-data:
    driver: local
```

#### .env (desde .env.template)

Copiar y personalizar:

```bash
cp .env.template .env
# Editar con nano/vim
nano .env
```

Variables críticas a modificar:
- `RCON_PASSWORD`: Generar contraseña segura
- `MEMORY`: Ajustar según RAM del VPS
- `MAX_PLAYERS`: Según capacidad del VPS
- `VIEW_DISTANCE`: Ajustar según CPU/RAM

### 3.3 Generar Password RCON Seguro

```bash
# En tu Mac
openssl rand -base64 32

# O en el VPS
openssl rand -base64 32
```

Copiar el resultado en `.env`:
```
RCON_PASSWORD=tu_password_generado_aqui
```

**⏱️ Tiempo estimado: 10-15 minutos**

---

## 4. Variables de Entorno

### 4.1 Archivo .env.template

Ya creado en este repositorio. Incluye:

```bash
# Básicas
CONTAINER_NAME=maztech-cobblemon-vps
SERVER_PORT=25565
MEMORY=4G
EULA=TRUE

# Modpack
MODPACK_PLATFORM=MODRINTH
MODRINTH_MODPACK=cobbleverse

# JVM (Aikar flags en VPS)
USE_AIKAR_FLAGS=true

# RCON (esencial para VPS)
ENABLE_RCON=true
RCON_PORT=25575
RCON_PASSWORD=GENERAR_UNO_SEGURO

# Mundo
LEVEL=world
GAMEMODE=survival
DIFFICULTY=normal
MAX_PLAYERS=20
VIEW_DISTANCE=10

# Seguridad
ONLINE_MODE=true
ENABLE_WHITELIST=false

# Backups automáticos
BACKUPS=true
BACKUP_INTERVAL=24h
BACKUP_RETENTION=7
```

### 4.2 Configuraciones por Tamaño de VPS

#### VPS Básico (4 CPU, 6GB RAM)
```bash
MEMORY=4G
USE_AIKAR_FLAGS=true
VIEW_DISTANCE=8
SIMULATION_DISTANCE=6
MAX_PLAYERS=15
MAX_TICK_TIME=60000
```

#### VPS Medio (6 CPU, 12GB RAM)
```bash
MEMORY=8G
USE_AIKAR_FLAGS=true
VIEW_DISTANCE=12
SIMULATION_DISTANCE=10
MAX_PLAYERS=30
```

#### VPS Premium (8+ CPU, 16GB+ RAM)
```bash
MEMORY=12G
USE_AIKAR_FLAGS=true
VIEW_DISTANCE=16
SIMULATION_DISTANCE=12
MAX_PLAYERS=50
```

**⏱️ Tiempo estimado: 5 minutos**

---

## 5. Primer Arranque en VPS

### 5.1 Preparar Archivos

```bash
# En el VPS
ssh root@tu-vps-ip
cd /opt/minecraft-server

# Renombrar compose
mv docker-compose.vps.yml docker-compose.yml

# Verificar estructura
ls -la
```

### 5.2 Iniciar Servidor

```bash
# Descargar imágenes
docker compose pull

# Primer arranque (sin detach para ver logs)
docker compose up

# Si todo va bien, detener y reiniciar en background
Ctrl+C
docker compose up -d
```

### 5.3 Verificar Logs en Tiempo Real

```bash
# Ver últimas 100 líneas
docker compose logs --tail 100 mc-server

# Ver logs en vivo
docker compose logs -f mc-server

# Buscar mensaje "Done"
docker compose logs mc-server | grep "Done"
```

### 5.4 Comandos Útiles Post-Arranque

```bash
# Ver jugadores online
docker exec mc-server rcon-cli "list"

# Guardar mundo
docker exec mc-server rcon-cli "save-all"

# Ver uso de recursos
docker stats mc-server

# Estado del contenedor
docker compose ps
```

### 5.5 Solución de Problemas Comunes

#### Error: Puerto ya en uso
```bash
# Ver qué usa el puerto
ss -tlnp | grep 25565

# Matar proceso o cambiar puerto en .env
```

#### Error: Permisos en data/
```bash
# Fix permisos
chown -R 1000:1000 /opt/minecraft-server/data
```

#### Error: Out of Memory
```bash
# Aumentar swap (emergencia)
fallocate -l 4G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile

# Reducir MEMORY en .env
```

**⏱️ Tiempo estimado: 15-30 minutos**

---

## 6. DNS y Dominio

### 6.1 Opciones de Conexión

| Método | Ejemplo | Pros | Contras |
|--------|---------|------|---------|
| IP Directa | `123.45.67.89` | Simple | Cambia si cambias VPS |
| Subdominio | `mc.tudominio.com` | Estable | Requiere dominio |
| Servicio DDNS | `tuserver.ddns.net` | Gratuito | Menos profesional |
| SRV Record | `_minecraft._tcp.mc.tudominio.com` | Oculta puerto | Configuración extra |

### 6.2 Configurar Subdominio (Recomendado)

En tu proveedor DNS (Cloudflare, Namecheap, etc.):

```
Tipo: A
Nombre: mc
Contenido: 123.45.67.89 (IP de tu VPS)
TTL: Auto
Proxy: DNS only (no proxy)
```

### 6.3 Configurar SRV Record (Ocultar Puerto)

```
Tipo: SRV
Nombre: _minecraft._tcp.mc
Prioridad: 0
Peso: 5
Puerto: 25565
Destino: mc.tudominio.com
TTL: Auto
```

Con SRV, los jugadores conectan a: `mc.tudominio.com` (sin puerto)

### 6.4 Verificar DNS

```bash
# Verificar propagación
dig mc.tudominio.com A
dig _minecraft._tcp.mc.tudominio.com SRV

# Verificar desde múltiples ubicaciones
nslookup mc.tudominio.com 8.8.8.8
```

**⏱️ Tiempo estimado: 5-15 minutos (más propagación DNS: 5 min - 24 horas)**

---

## 7. Monitoreo

### 7.1 Monitoreo Básico (Incluido)

El `docker-compose.vps.yml` incluye healthcheck:

```bash
# Ver estado de salud
docker inspect --format='{{.State.Health.Status}}' mc-server

# Últimos healthchecks
docker inspect --format='{{json .State.Health}}' mc-server | jq
```

### 7.2 Script de Monitoreo

Crear `monitor.sh` en el VPS:

```bash
#!/bin/bash
# monitor.sh - Monitoreo básico del servidor

CONTAINER="mc-server"
LOG_FILE="/opt/minecraft-server/monitor.log"

# Verificar si el contenedor está corriendo
if ! docker ps --format '{{.Names}}' | grep -q "^${CONTAINER}$"; then
    echo "$(date): ❌ Contenedor ${CONTAINER} NO está corriendo" | tee -a "${LOG_FILE}"
    # Intentar reiniciar
    cd /opt/minecraft-server && docker compose up -d
    echo "$(date): 🔄 Intento de reinicio" | tee -a "${LOG_FILE}"
else
    # Verificar uso de recursos
    STATS=$(docker stats --no-stream --format 'CPU: {{.CPUPerc}} RAM: {{.MemPerc}}' "${CONTAINER}")
    echo "$(date): ✅ ${STATS}" | tee -a "${LOG_FILE}"
fi
```

Agregar a crontab:
```bash
# Editar crontab
crontab -e

# Agregar línea (cada 5 minutos)
*/5 * * * * /opt/minecraft-server/monitor.sh
```

### 7.3 Monitoreo Avanzado (Opcional)

#### Usando Netdata (Recomendado)

```bash
# Instalar Netdata
curl https://get.netdata.cloud/kickstart.sh | sh

# Acceder: http://tu-vps-ip:19999
```

#### Usando Prometheus + Grafana

```bash
# Añadir al docker-compose.yml
  prometheus:
    image: prom/prometheus
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml
    ports:
      - "127.0.0.1:9090:9090"

  grafana:
    image: grafana/grafana
    ports:
      - "127.0.0.1:3000:3000"
```

### 7.4 Alertas (Opcional)

Configurar alertas por email/Discord cuando:
- El servidor se cae
- Uso de RAM > 90%
- Uso de disco > 85%
- Jugadores reportan lag

**⏱️ Tiempo estimado: 15-30 minutos (básico), 1-2 horas (avanzado)**

---

## 8. Rollback Plan

### 8.1 Estrategia de Rollback

Si algo falla, tienes **3 niveles** de rollback:

#### Nivel 1: Rollback Rápido (Datos intactos)
```bash
# En el VPS - Detener servidor
cd /opt/minecraft-server
docker compose down

# En tu Mac - Iniciar servidor local
cd ~/minecraft-server
docker compose up -d

# Redirigir jugadores a IP local o Playit
```

**Tiempo:** < 5 minutos

#### Nivel 2: Restaurar desde Backup en VPS
```bash
# En el VPS
systemctl stop docker
rm -rf /opt/minecraft-server/data/*
tar xzf /opt/minecraft-server/backups/minecraft-backup-YYYYMMDD.tar.gz -C /
systemctl start docker
cd /opt/minecraft-server && docker compose up -d
```

**Tiempo:** 10-30 minutos

#### Nivel 3: Volver a Mac Local Completo
```bash
# 1. Backup datos del VPS (por si acaso)
rsync -avz root@tu-vps-ip:/opt/minecraft-server/data/ ./data-vps-backup/

# 2. Restaurar backup original en Mac
cd ~/minecraft-server
rm -rf data/*
tar xzf backups/minecraft-backup-YYYYMMDD.tar.gz

# 3. Iniciar servidor local
docker compose up -d
```

**Tiempo:** 30-60 minutos

### 8.2 Checklist Pre-Migración (Para Rollback Rápido)

Antes de empezar, asegurar:
- [ ] Backup local creado y verificado
- [ ] Servidor local funciona y puede reiniciarse
- [ ] Playit tunnel configurado (para redirección rápida)
- [ ] Lista de jugadores notificada del mantenimiento
- [ ] Ventana de mantenimiento definida (ej: 2 horas)

### 8.3 Comunicación con Jugadores

Plantilla de mensaje:
```
🔧 Mantenimiento del Servidor
📅 Fecha: [Fecha]
⏰ Duración estimada: 2 horas
🔄 Estado: Migrando a VPS para mejor performance

Durante el mantenimiento:
❌ Servidor offline
✅ IP puede cambiar (notificaremos la nueva)

Gracias por la paciencia! 🙏
```

**⏱️ Tiempo estimado: 10 minutos (preparar plan)**

---

## 9. Checklist de Verificación

### 9.1 Pre-Migración

- [ ] Backup local creado (`backup-local.sh`)
- [ ] Backup verificado (tamaño razonable, checksum OK)
- [ ] VPS contratado y accesible por SSH
- [ ] Docker instalado en VPS
- [ ] Firewall configurado (puerto 25565 abierto)
- [ ] `.env` configurado con RCON password seguro
- [ ] `docker-compose.vps.yml` revisado
- [ ] Jugadores notificados del mantenimiento

### 9.2 Durante Migración

- [ ] Archivos transferidos completamente
- [ ] Permisos correctos en VPS (`chown -R 1000:1000`)
- [ ] `.env` copiado al VPS
- [ ] `docker-compose.yml` renombrado correctamente
- [ ] Imágenes Docker descargadas (`docker compose pull`)
- [ ] Primer arranque sin errores
- [ ] Mensaje "Done" aparece en logs

### 9.3 Post-Migración

- [ ] Contenedor corriendo (`docker ps`)
- [ ] Puerto escuchando (`ss -tlnp | grep 25565`)
- [ ] Conexión TCP exitosa desde local (`nc -z vps-ip 25565`)
- [ ] Servidor responde a ping de Minecraft
- [ ] Jugador de prueba puede conectarse
- [ ] World cargado correctamente
- [ ] Mods funcionando (verificar con `/mods` en juego)
- [ ] RCON funciona (`docker exec mc-server rcon-cli list`)
- [ ] Backup automático configurado
- [ ] DNS/apuntamiento configurado
- [ ] Monitor básico funcionando
- [ ] Rollback plan documentado

### 9.4 Verificación Automática

Ejecutar en tu Mac:
```bash
chmod +x verify.sh
./verify.sh
```

Debe mostrar:
```
[PASS] Contenedor Minecraft está corriendo
[PASS] Puerto 25565 está escuchando
[PASS] Servidor reporta 'Done'
[PASS] Healthcheck: healthy
[PASS] Conexión TCP exitosa
...
✅ Todos los tests pasaron. Servidor listo!
```

**⏱️ Tiempo estimado: 15-20 minutos**

---

## 10. Estimación de Tiempos

### Resumen por Fase

| Fase | Tiempo Estimado | Dependencias |
|------|----------------|--------------|
| 1. Preparar VPS | 15-30 min | - |
| 2. Transferir archivos | 30 min - 2 hrs | Tamaño de data/ (6.4GB ≈ 30-60 min) |
| 3. Migrar configuración | 10-15 min | - |
| 4. Variables de entorno | 5 min | - |
| 5. Primer arranque | 15-30 min | Descarga de mods |
| 6. DNS/dominio | 5-15 min + propagación | - |
| 7. Monitoreo | 15-30 min | - |
| 8. Rollback plan | 10 min | - |
| 9. Verificación | 15-20 min | - |
| **TOTAL** | **2-4.5 horas** | - |

### Factores que Afectan el Tiempo

- **Tamaño de data/**: 6.4GB actuales
- **Velocidad de subida**: Tu conexión de internet
- **Descarga de mods**: Primera vez descarga todo el modpack
- **Generación de mundo**: Si el mundo es nuevo (no es el caso)
- **DNS**: Propagación puede tardar hasta 24 horas (usar TTL bajo)

### Ventana de Mantenimiento Recomendada

Para un servidor con jugadores activos:
- **Mínimo:** 3 horas
- **Recomendado:** 4 horas
- **Con margen:** 6 horas

---

## 📦 Scripts Incluidos

### backup-local.sh
Crea backup comprimido de data/ con checksum.

### migrate.sh
Script completo de migración:
1. Verifica requisitos
2. Prepara VPS
3. Transfiere archivos
4. Inicia servidor

### verify.sh
Verificación post-migración:
- Contenedor corriendo
- Puerto escuchando
- Logs muestran "Done"
- Healthcheck healthy
- Conectividad de red
- Protocolo Minecraft
- Espacio en disco
- RCON funcional

---

## 🔗 Referencias Rápidas

### Comandos Docker Útiles

```bash
# Ver logs
docker compose logs -f mc-server

# Reiniciar
docker compose restart mc-server

# Ejecutar comando RCON
docker exec mc-server rcon-cli "op Jugador"

# Backup manual
docker exec mc-server rcon-cli "save-all"
rsync -avz data/ backups/manual-$(date +%Y%m%d)/

# Actualizar servidor
docker compose pull
docker compose up -d
```

### Acceso VPS

```bash
# SSH
ssh root@tu-vps-ip

# Logs en vivo
ssh root@tu-vps-ip "docker compose -f /opt/minecraft-server/docker-compose.yml logs -f mc-server"
```

---

## ❓ Troubleshooting

### Problema: Servidor se reinicia constantemente
```bash
# Ver logs de error
docker compose logs --tail 100 mc-server

# Posibles causas:
# - Falta memoria (aumentar swap o reducir MEMORY)
# - Permisos incorrectos (chown -R 1000:1000 data/)
# - EULA no aceptada (verificar EULA=TRUE)
```

### Problema: Jugadores no pueden conectar
```bash
# Verificar firewall
ufw status

# Verificar puerto
ss -tlnp | grep 25565

# Verificar IP
ip addr show
```

### Problema: Performance pobre
```bash
# Verificar recursos
docker stats mc-server
htop

# Ajustar:
# - Reducir VIEW_DISTANCE
# - Reducir MAX_PLAYERS
# - Aumentar RAM del VPS
# - Usar SSD en vez de HDD
```

---

## ✅ Éxito!

Si llegaste aquí y `verify.sh` muestra todos los checks pasados, ¡tu servidor está migrado y funcionando en el VPS!

**Beneficios obtenidos:**
- 🚀 Mejor latencia para jugadores
- 🔄 Servidor 24/7 (sin depender de tu Mac)
- 📈 Escalable (puedes upgradear el VPS)
- 🛡️ Mejor seguridad (VPS dedicado)
- 💾 Backups automáticos
- 📊 Monitoreo profesional

**Soporte:**
- Logs: `docker compose logs -f mc-server`
- Estado: `docker compose ps`
- Recursos: `docker stats`
- RCON: `docker exec mc-server rcon-cli "comando"`

---

*Guía generada para migración de MazTech Cobblemon Server*
*Fecha: 2026*
