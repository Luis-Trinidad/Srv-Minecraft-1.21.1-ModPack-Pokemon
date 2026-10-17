#!/bin/bash
# =============================================================================
# backup-local.sh - Backup del servidor Minecraft local (Mac)
# =============================================================================
# Uso: ./backup-local.sh
# Crea backup comprimido de data/ con timestamp
# =============================================================================

set -euo pipefail

# Configuración
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="${SCRIPT_DIR}/data"
BACKUP_DIR="${SCRIPT_DIR}/backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_NAME="minecraft-backup-${TIMESTAMP}"

# Colores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Funciones
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[OK]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Verificar que data/ existe
if [ ! -d "${DATA_DIR}" ]; then
    log_error "No se encontró el directorio data/ en ${DATA_DIR}"
    exit 1
fi

# Crear directorio de backups
mkdir -p "${BACKUP_DIR}"

# Verificar espacio disponible
DATA_SIZE=$(du -sh "${DATA_DIR}" | cut -f1)
AVAILABLE_SPACE=$(df -h "${BACKUP_DIR}" | awk 'NR==2 {print $4}')
log_info "Tamaño de data/: ${DATA_SIZE}"
log_info "Espacio disponible: ${AVAILABLE_SPACE}"

# Preguntar confirmación
read -p "¿Crear backup? (s/N): " confirm
if [[ ! $confirm =~ ^[Ss]$ ]]; then
    log_info "Backup cancelado"
    exit 0
fi

# Detener contenedores antes de backup
log_info "Deteniendo contenedores..."
cd "${SCRIPT_DIR}"
docker compose down 2>/dev/null || true

# Crear backup
log_info "Creando backup: ${BACKUP_NAME}.tar.gz"
echo "Esta operación puede tardar varios minutos..."

# Excluir archivos innecesarios del backup
tar czf "${BACKUP_DIR}/${BACKUP_NAME}.tar.gz" \
    --exclude='*.log' \
    --exclude='logs/*' \
    --exclude='debug/*' \
    --exclude='crash-reports/*' \
    --exclude='.cache/*' \
    --exclude='.fabric/remappedJars/*' \
    -C "${SCRIPT_DIR}" \
    data/

BACKUP_SIZE=$(du -sh "${BACKUP_DIR}/${BACKUP_NAME}.tar.gz" | cut -f1)
log_success "Backup creado: ${BACKUP_DIR}/${BACKUP_NAME}.tar.gz"
log_success "Tamaño del backup: ${BACKUP_SIZE}"

# Crear suma de verificación
shasum -a 256 "${BACKUP_DIR}/${BACKUP_NAME}.tar.gz" > "${BACKUP_DIR}/${BACKUP_NAME}.sha256"
log_success "Checksum creado: ${BACKUP_DIR}/${BACKUP_NAME}.sha256"

# Listar backups existentes
log_info "Backups existentes:"
ls -lh "${BACKUP_DIR}"/*.tar.gz 2>/dev/null | awk '{print "  " $9 " (" $5 ")"}'

# Instrucciones finales
echo ""
log_success "✅ Backup local completado"
echo ""
echo "Archivos generados:"
echo "  📦 ${BACKUP_DIR}/${BACKUP_NAME}.tar.gz"
echo "  🔐 ${BACKUP_DIR}/${BACKUP_NAME}.sha256"
echo ""
echo "Siguiente paso: ejecutar migrate.sh para transferir al VPS"
