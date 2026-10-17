#!/bin/bash
set -euo pipefail

# =============================================================================
# Minecraft Server Security Hardening Script
# Para VPS Ubuntu/Debian - Ejecutar como root
# =============================================================================

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuracion
MINECRAFT_USER="minecraft"
MINECRAFT_UID="1000"
MINECRAFT_GID="1000"
MINECRAFT_DIR="/opt/minecraft"
BACKUP_DIR="${MINECRAFT_DIR}/backups"
DATA_DIR="${MINECRAFT_DIR}/data"
SCRIPTS_DIR="${MINECRAFT_DIR}/scripts"
LOGS_DIR="${MINECRAFT_DIR}/logs"

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_section() {
    echo -e "\n${BLUE}=== $1 ===${NC}"
}

# =============================================================================
# 1. VALIDACIONES INICIALES
# =============================================================================
log_section "Validaciones Iniciales"

if [[ $EUID -ne 0 ]]; then
   log_error "Este script debe ejecutarse como root"
   exit 1
fi

if ! command -v apt-get &> /dev/null; then
    log_error "Este script requiere un sistema basado en Debian/Ubuntu"
    exit 1
fi

log_info "Validaciones completadas"

# =============================================================================
# 2. ACTUALIZACION DEL SISTEMA
# =============================================================================
log_section "Actualizacion del Sistema"

apt-get update
apt-get upgrade -y
apt-get autoremove -y
apt-get autoclean

log_info "Sistema actualizado"

# =============================================================================
# 3. INSTALACION DE DEPENDENCIAS
# =============================================================================
log_section "Instalacion de Dependencias"

apt-get install -y \
    apt-transport-https \
    ca-certificates \
    curl \
    gnupg \
    lsb-release \
    software-properties-common \
    ufw \
    fail2ban \
    cron \
    logrotate \
    htop \
    iotop \
    iftop \
    nethogs \
    nmap \
    rkhunter \
    chkrootkit

log_info "Dependencias instaladas"

# =============================================================================
# 4. INSTALACION DE DOCKER
# =============================================================================
log_section "Instalacion de Docker"

if ! command -v docker &> /dev/null; then
    # Remover versiones antiguas si existen
    apt-get remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true
    
    # Instalar desde repositorio oficial
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    chmod a+r /etc/apt/keyrings/docker.gpg
    
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
      $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
    
    apt-get update
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    
    systemctl enable docker
    systemctl start docker
    
    log_info "Docker instalado"
else
    log_info "Docker ya esta instalado"
fi

# =============================================================================
# 5. CONFIGURACION DE USUARIO MINECRAFT
# =============================================================================
log_section "Configuracion de Usuario Minecraft"

# Crear grupo
if ! getent group "${MINECRAFT_GID}" &> /dev/null; then
    groupadd -g "${MINECRAFT_GID}" "${MINECRAFT_USER}"
    log_info "Grupo ${MINECRAFT_USER} creado (GID: ${MINECRAFT_GID})"
else
    log_warn "Grupo con GID ${MINECRAFT_GID} ya existe"
fi

# Crear usuario
if ! id "${MINECRAFT_USER}" &> /dev/null; then
    useradd -u "${MINECRAFT_UID}" -g "${MINECRAFT_GID}" -s /bin/false -M "${MINECRAFT_USER}"
    log_info "Usuario ${MINECRAFT_USER} creado (UID: ${MINECRAFT_UID})"
else
    log_warn "Usuario ${MINECRAFT_USER} ya existe"
fi

# Agregar usuario al grupo docker
usermod -aG docker "${MINECRAFT_USER}" || true

# =============================================================================
# 6. CREACION DE DIRECTORIOS
# =============================================================================
log_section "Creacion de Directorios"

mkdir -p "${MINECRAFT_DIR}"
mkdir -p "${DATA_DIR}"
mkdir -p "${BACKUP_DIR}"
mkdir -p "${SCRIPTS_DIR}"
mkdir -p "${LOGS_DIR}"
mkdir -p "${MINECRAFT_DIR}/server"

# Permisos restrictivos
chown -R "${MINECRAFT_USER}:${MINECRAFT_USER}" "${MINECRAFT_DIR}"
chmod 750 "${MINECRAFT_DIR}"
chmod 750 "${DATA_DIR}"
chmod 750 "${BACKUP_DIR}"
chmod 750 "${SCRIPTS_DIR}"
chmod 750 "${LOGS_DIR}"

log_info "Directorios creados con permisos seguros"

# =============================================================================
# 7. CONFIGURACION DE FIREWALL (UFW)
# =============================================================================
log_section "Configuracion de Firewall (UFW)"

# Resetear UFW a defaults seguros
ufw --force reset

# Politicas por defecto
ufw default deny incoming
ufw default allow outgoing

# SSH (ajustar puerto si usas uno diferente)
ufw allow ssh

# Docker requiere configuracion especial
# Nota: Las reglas de Docker pueden sobrescribir UFW
# Ver: https://github.com/chaifeng/ufw-docker

# Si NO usas Playit y necesitas acceso directo a Minecraft (no recomendado):
# ufw allow from YOUR_IP to any port 25565 proto tcp

# Si usas Playit, NO abras el puerto 25565
# El tunnel se conecta desde dentro, no necesita puerto entrante

ufw --force enable

log_info "UFW configurado y activado"
log_warn "Puerto 25565 NO expuesto publicamente (usa Playit como tunnel)"

# =============================================================================
# 8. CONFIGURACION DE FAIL2BAN
# =============================================================================
log_section "Configuracion de Fail2ban"

cat > /etc/fail2ban/jail.local << 'EOF'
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

[docker-compose]
enabled = true
port = all
filter = docker-compose
logpath = /var/log/docker-compose.log
maxretry = 5
bantime = 3600
EOF

# Crear filtro para Docker Compose (opcional)
cat > /etc/fail2ban/filter.d/docker-compose.conf << 'EOF'
[Definition]
failregex = ^.*Invalid user.*from <HOST>.*$
            ^.*Failed password for.*from <HOST>.*$
ignoreregex = 
EOF

systemctl enable fail2ban
systemctl restart fail2ban

log_info "Fail2ban configurado y activado"

# =============================================================================
# 9. GENERACION DE ARCHIVO .env
# =============================================================================
log_section "Generacion de Archivo .env"

ENV_FILE="${MINECRAFT_DIR}/server/.env"

if [ ! -f "${ENV_FILE}" ]; then
    cat > "${ENV_FILE}" << EOF
# =============================================================================
# Minecraft Server Environment Variables
# =============================================================================
# WARNING: Nunca commitear este archivo a Git
# Permisos recomendados: chmod 600 .env

# Playit.gg Secret Key (obtener desde https://playit.gg/account/agents)
# REEMPLAZAR ESTE VALOR CON TU CLAVE REAL
PLAYIT_SECRET_KEY=REPLACE_ME_WITH_YOUR_SECRET_KEY_FROM_PLAYIT_GG

# RCON Password (si habilitas RCON)
# Generar con: openssl rand -base64 32
RCON_PASSWORD=REPLACE_ME_WITH_STRONG_PASSWORD
EOF

    chmod 600 "${ENV_FILE}"
    chown "${MINECRAFT_USER}:${MINECRAFT_USER}" "${ENV_FILE}"
    
    log_warn "Archivo .env creado en ${ENV_FILE}"
    log_warn "REEMPLAZA 'REPLACE_ME_WITH_YOUR_SECRET_KEY_FROM_PLAYIT_GG' con tu clave real"
else
    log_info "Archivo .env ya existe"
fi

# =============================================================================
# 10. SCRIPT DE BACKUP
# =============================================================================
log_section "Script de Backup"

BACKUP_SCRIPT="${SCRIPTS_DIR}/backup.sh"

cat > "${BACKUP_SCRIPT}" << 'EOF'
#!/bin/bash
set -euo pipefail

# Minecraft World Backup Script
# Ejecutar via cron: 0 */6 * * *

BACKUP_DIR="/opt/minecraft/backups"
DATA_DIR="/opt/minecraft/data"
LOGS_DIR="/opt/minecraft/logs"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
RETENTION_DAYS=7
MIN_FREE_SPACE_GB=10

# Crear directorios
mkdir -p "${BACKUP_DIR}"
mkdir -p "${LOGS_DIR}"

# Verificar espacio libre
AVAILABLE_GB=$(df -BG "${BACKUP_DIR}" | awk 'NR==2 {print $4}' | sed 's/G//')
if [ "${AVAILABLE_GB}" -lt "${MIN_FREE_SPACE_GB}" ]; then
    echo "[ERROR] Espacio insuficiente: ${AVAILABLE_GB}GB disponible, ${MIN_FREE_SPACE_GB}GB requeridos"
    exit 1
fi

# Crear backup
echo "[INFO] Iniciando backup: ${TIMESTAMP}"
tar czf "${BACKUP_DIR}/world_${TIMESTAMP}.tar.gz" -C "${DATA_DIR}" . \
    2>"${LOGS_DIR}/backup_${TIMESTAMP}.log"

# Verificar integridad
if tar tzf "${BACKUP_DIR}/world_${TIMESTAMP}.tar.gz" > /dev/null 2>&1; then
    echo "[INFO] Backup completado: world_${TIMESTAMP}.tar.gz"
else
    echo "[ERROR] Backup corrupto: world_${TIMESTAMP}.tar.gz"
    rm -f "${BACKUP_DIR}/world_${TIMESTAMP}.tar.gz"
    exit 1
fi

# Limpiar backups antiguos
DELETED=$(find "${BACKUP_DIR}" -name "world_*.tar.gz" -mtime +${RETENTION_DAYS} -delete -print | wc -l)
echo "[INFO] Backups eliminados por antiguedad: ${DELETED}"

# Reporte
BACKUP_COUNT=$(ls -1 "${BACKUP_DIR}"/world_*.tar.gz 2>/dev/null | wc -l)
BACKUP_SIZE=$(du -sh "${BACKUP_DIR}" | cut -f1)
echo "[INFO] Total backups: ${BACKUP_COUNT}, Tamano total: ${BACKUP_SIZE}"
EOF

chmod +x "${BACKUP_SCRIPT}"
chown "${MINECRAFT_USER}:${MINECRAFT_USER}" "${BACKUP_SCRIPT}"

log_info "Script de backup creado en ${BACKUP_SCRIPT}"

# =============================================================================
# 11. CRON JOBS
# =============================================================================
log_section "Configuracion de Cron Jobs"

# Backup cada 6 horas
(crontab -u "${MINECRAFT_USER}" -l 2>/dev/null || true; echo "0 */6 * * * ${SCRIPTS_DIR}/backup.sh >> ${LOGS_DIR}/cron-backup.log 2>&1") | crontab -u "${MINECRAFT_USER}" -

# Rotacion de logs (usar logrotate en su lugar si es posible)
(crontab -u "${MINECRAFT_USER}" -l 2>/dev/null || true; echo "0 0 * * * find ${LOGS_DIR} -name '*.log' -mtime +30 -delete") | crontab -u "${MINECRAFT_USER}" -

log_info "Cron jobs configurados"

# =============================================================================
# 12. CONFIGURACION DE LOGROTATE
# =============================================================================
log_section "Configuracion de Logrotate"

cat > /etc/logrotate.d/minecraft-server << EOF
${LOGS_DIR}/*.log {
    daily
    rotate 14
    compress
    delaycompress
    missingok
    notifempty
    create 640 ${MINECRAFT_USER} ${MINECRAFT_USER}
}
EOF

log_info "Logrotate configurado"

# =============================================================================
# 13. CONFIGURACIONES DE SEGURIDAD ADICIONALES
# =============================================================================
log_section "Seguridad Adicional"

# Deshabilitar password auth en SSH (usar keys)
if [ -f /etc/ssh/sshd_config ]; then
    sed -i 's/#PasswordAuthentication yes/PasswordAuthentication no/' /etc/ssh/sshd_config
    sed -i 's/PasswordAuthentication yes/PasswordAuthentication no/' /etc/ssh/sshd_config
    systemctl restart sshd
    log_info "Autenticacion por password en SSH deshabilitada (usa keys)"
fi

# Deshabilitar root login via SSH
if [ -f /etc/ssh/sshd_config ]; then
    sed -i 's/#PermitRootLogin yes/PermitRootLogin no/' /etc/ssh/sshd_config
    sed -i 's/PermitRootLogin yes/PermitRootLogin no/' /etc/ssh/sshd_config
    systemctl restart sshd
    log_info "Root login via SSH deshabilitado"
fi

# Configurar kernel parameters para seguridad
cat >> /etc/sysctl.conf << 'EOF'
# Prevencion de ataques de red
net.ipv4.conf.all.rp_filter=1
net.ipv4.conf.default.rp_filter=1
net.ipv4.icmp_echo_ignore_broadcasts=1
net.ipv4.tcp_syncookies=1

# Prevencion de IP spoofing
net.ipv4.conf.all.accept_source_route=0
net.ipv4.conf.default.accept_source_route=0
EOF

sysctl -p

log_info "Parametros del kernel actualizados"

# =============================================================================
# 14. VERIFICACION FINAL
# =============================================================================
log_section "Verificacion Final"

# Verificar Docker
if systemctl is-active --quiet docker; then
    log_info "Docker: ACTIVO"
else
    log_error "Docker: INACTIVO"
fi

# Verificar UFW
if ufw status | grep -q "Status: active"; then
    log_info "UFW: ACTIVO"
else
    log_warn "UFW: INACTIVO"
fi

# Verificar Fail2ban
if systemctl is-active --quiet fail2ban; then
    log_info "Fail2ban: ACTIVO"
else
    log_warn "Fail2ban: INACTIVO"
fi

# Verificar permisos
if [ "$(stat -c '%a' "${ENV_FILE}")" = "600" ]; then
    log_info "Permisos .env: CORRECTOS (600)"
else
    log_warn "Permisos .env: INCORRECTOS"
fi

# Verificar espacio
AVAILABLE=$(df -BG "${BACKUP_DIR}" | awk 'NR==2 {print $4}' | sed 's/G//')
log_info "Espacio disponible para backups: ${AVAILABLE}GB"

# =============================================================================
# RESUMEN Y SIGUIENTES PASOS
# =============================================================================
log_section "Resumen de Instalacion"

cat << 'EOF'

=============================================
HARDENING COMPLETADO
=============================================

SERVICIOS INSTALADOS:
  [✓] Docker + Docker Compose
  [✓] UFW (Firewall)
  [✓] Fail2ban
  [✓] Cron + Backup automation
  [✓] Logrotate

SEGURIDAD APLICADA:
  [✓] Usuario no-root (minecraft:1000)
  [✓] Directorios con permisos restrictivos
  [✓] SSH: password auth deshabilitado
  [✓] SSH: root login deshabilitado
  [✓] Kernel hardening

=============================================
SIGUIENTES PASOS MANUALES (IMPORTANTE):
=============================================

1. CONFIGURAR .env:
   nano /opt/minecraft/server/.env
   # Reemplazar PLAYIT_SECRET_KEY con tu clave real

2. COPIAR docker-compose.secure.yml:
   cp docker-compose.secure.yml /opt/minecraft/server/docker-compose.yml

3. AJUSTAR PERMISOS DE DATA:
   chown -R 1000:1000 /opt/minecraft/data

4. INICIAR SERVIDOR:
   cd /opt/minecraft/server
   docker compose up -d

5. VERIFICAR ESTADO:
   docker compose ps
   docker compose logs -f

6. CONFIGURAR BACKUPS OFFSITE (opcional):
   # Instalar rclone para sincronizacion a S3/GDrive
   # o configurar rsync a servidor remoto

7. MONITOREO:
   # Considerar instalar Netdata o Prometheus+Grafana

8. VERIFICAR FIREWALL:
   ufw status verbose

9. VERIFICAR FAIL2BAN:
   fail2ban-client status

10. DOCUMENTAR:
    # Mantener un registro de cambios en /opt/minecraft/docs/

=============================================
COMANDOS UTILES:
=============================================

Ver logs:
  docker compose logs -f mc-server
  docker compose logs -f playit

Backup manual:
  /opt/minecraft/scripts/backup.sh

Ver estadisticas:
  docker stats

Restart servicios:
  docker compose restart

Actualizar imagenes:
  docker compose pull
  docker compose up -d

=============================================
ADVERTENCIAS:
=============================================

- NUNCA ejecutes 'docker compose' como root
- NUNCA commitees .env a Git
- NUNCA expongas RCON publicamente
- ROTA tu SECRET_KEY de Playit si estuvo expuesta
- REALIZA backups de prueba mensualmente

EOF

log_info "Script completado. Revisa los mensajes de ADVERTENCIA arriba."
