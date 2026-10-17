#!/bin/bash
# =============================================================================
# migrate.sh - Migrar servidor Minecraft desde Mac local a VPS Linux
# =============================================================================
# Uso: 
#   1. Editar las variables de VPS abajo
#   2. chmod +x migrate.sh
#   3. ./migrate.sh
# =============================================================================

set -euo pipefail

# =============================================================================
# CONFIGURACIÓN - EDITAR ESTAS VARIABLES
# =============================================================================

VPS_HOST="tu-vps.ejemplo.com"        # IP o dominio del VPS
VPS_USER="root"                       # Usuario SSH (recomendado: crear usuario dedicado)
VPS_PORT="22"                         # Puerto SSH
VPS_MINECRAFT_DIR="/opt/minecraft-server"  # Directorio destino en VPS
LOCAL_DATA_DIR="./data"               # Directorio local data/
LOCAL_BACKUP_DIR="./backups"          # Directorio local backups/

# Archivos a transferir (excluyendo data/ que se transfiere por rsync)
CONFIG_FILES=(
    "docker-compose.vps.yml"
    ".env"
    "DOCKER_GUIA.md"
)

# =============================================================================
# NO EDITAR DEBAJO DE ESTA LÍNEA
# =============================================================================

# Colores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[OK]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Verificar herramientas necesarias
check_requirements() {
    log_info "Verificando requisitos..."
    
    command -v ssh >&/dev/null || { log_error "ssh no está instalado"; exit 1; }
    command -v rsync >&/dev/null || { log_error "rsync no está instalado"; exit 1; }
    command -v docker >&/dev/null || { log_warn "docker no está instalado localmente (opcional)"; }
    
    log_success "Requisitos verificados"
}

# Verificar conexión SSH
verify_ssh() {
    log_info "Verificando conexión SSH a ${VPS_HOST}..."
    if ! ssh -p "${VPS_PORT}" -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new "${VPS_USER}@${VPS_HOST}" "echo 'Conexión OK'" >/dev/null 2>&1; then
        log_error "No se puede conectar al VPS. Verifica:"
        log_error "  - La IP/dominio es correcto"
        log_error "  - El puerto SSH está abierto"
        log_error "  - Tienes acceso SSH (clave o password)"
        exit 1
    fi
    log_success "Conexión SSH verificada"
}

# Verificar archivos locales
verify_local_files() {
    log_info "Verificando archivos locales..."
    
    if [ ! -d "${LOCAL_DATA_DIR}" ]; then
        log_error "No se encontró ${LOCAL_DATA_DIR}/"
        exit 1
    fi
    
    if [ ! -f ".env" ]; then
        log_warn "No se encontró .env - usando .env.template"
        if [ ! -f ".env.template" ]; then
            log_error "No se encontró .env.template"
            exit 1
        fi
        cp .env.template .env
        log_warn "Por favor edita .env antes de continuar"
        exit 1
    fi
    
    log_success "Archivos locales verificados"
}

# Preparar VPS
prepare_vps() {
    log_info "Preparando VPS..."
    
    ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" << EOF
        set -e
        echo "[VPS] Creando directorios..."
        mkdir -p ${VPS_MINECRAFT_DIR}
        mkdir -p ${VPS_MINECRAFT_DIR}/backups
        
        echo "[VPS] Verificando Docker..."
        if ! command -v docker >&/dev/null; then
            echo "[VPS] Instalando Docker..."
            curl -fsSL https://get.docker.com | sh
            usermod -aG docker ${VPS_USER}
        fi
        
        echo "[VPS] Verificando Docker Compose..."
        if ! command -v docker compose >&/dev/null; then
            echo "[VPS] Docker Compose no encontrado"
            exit 1
        fi
        
        echo "[VPS] Verificando espacio..."
        df -h /
EOF
    
    log_success "VPS preparado"
}

# Transferir archivos de configuración
transfer_config() {
    log_info "Transfiriendo archivos de configuración..."
    
    for file in "${CONFIG_FILES[@]}"; do
        if [ -f "${file}" ]; then
            scp -P "${VPS_PORT}" "${file}" "${VPS_USER}@${VPS_HOST}:${VPS_MINECRAFT_DIR}/"
            log_success "Transferido: ${file}"
        else
            log_warn "No encontrado: ${file}"
        fi
    done
}

# Transferir datos con rsync
transfer_data() {
    log_info "Transfiriendo datos (esto puede tardar varios minutos)..."
    log_info "Tamaño estimado: $(du -sh "${LOCAL_DATA_DIR}" | cut -f1)"
    
    # Opciones rsync optimizadas para transferencia grande
    rsync -avz --progress \
        --exclude='*.log' \
        --exclude='logs/' \
        --exclude='debug/' \
        --exclude='crash-reports/' \
        --exclude='.cache/' \
        --exclude='.fabric/remappedJars/' \
        -e "ssh -p ${VPS_PORT}" \
        "${LOCAL_DATA_DIR}/" \
        "${VPS_USER}@${VPS_HOST}:${VPS_MINECRAFT_DIR}/data/"
    
    log_success "Datos transferidos"
}

# Iniciar servidor en VPS
start_vps_server() {
    log_info "Iniciando servidor en VPS..."
    
    ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" << EOF
        set -e
        cd ${VPS_MINECRAFT_DIR}
        
        echo "[VPS] Renombrando docker-compose..."
        mv docker-compose.vps.yml docker-compose.yml 2>/dev/null || true
        
        echo "[VPS] Descargando imágenes..."
        docker compose pull
        
        echo "[VPS] Iniciando servidor..."
        docker compose up -d
        
        echo "[VPS] Esperando inicio (30s)..."
        sleep 30
        
        echo "[VPS] Estado de contenedores:"
        docker compose ps
EOF
    
    log_success "Servidor iniciado en VPS"
}

# Verificar servidor
verify_server() {
    log_info "Verificando servidor..."
    
    ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" << EOF
        set -e
        cd ${VPS_MINECRAFT_DIR}
        
        echo "[VPS] Verificando logs..."
        docker compose logs --tail 50 mc-server
        
        echo ""
        echo "[VPS] Verificando puertos..."
        ss -tlnp | grep 25565 || echo "Puerto 25565 no detectado (puede ser normal si aún inicia)"
EOF
}

# Main
main() {
    echo "====================================================================="
    echo "  🚀 Migración de Servidor Minecraft: Mac Local → VPS Linux"
    echo "====================================================================="
    echo ""
    echo "Configuración:"
    echo "  VPS: ${VPS_USER}@${VPS_HOST}:${VPS_PORT}"
    echo "  Directorio VPS: ${VPS_MINECRAFT_DIR}"
    echo ""
    
    read -p "¿Continuar con la migración? (s/N): " confirm
    if [[ ! $confirm =~ ^[Ss]$ ]]; then
        log_info "Migración cancelada"
        exit 0
    fi
    
    check_requirements
    verify_local_files
    verify_ssh
    prepare_vps
    transfer_config
    transfer_data
    start_vps_server
    verify_server
    
    echo ""
    echo "====================================================================="
    log_success "✅ Migración completada"
    echo "====================================================================="
    echo ""
    echo "Próximos pasos:"
    echo "  1. Verificar logs: ssh ${VPS_USER}@${VPS_HOST} 'docker compose logs -f mc-server'"
    echo "  2. Probar conexión: Conectar a ${VPS_HOST}:25565"
    echo "  3. Ejecutar verify.sh para verificación completa"
    echo ""
    echo "Rollback (si algo falla):"
    echo "  ssh ${VPS_USER}@${VPS_HOST} 'cd ${VPS_MINECRAFT_DIR} && docker compose down'"
    echo "  Iniciar servidor local: docker compose up -d"
    echo ""
}

main "$@"
