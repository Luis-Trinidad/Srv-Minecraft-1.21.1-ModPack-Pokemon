#!/bin/bash
# ============================================
# Script de backup para MC Chocolate Edition
# ============================================

BACKUP_DIR="./backups"
DATA_DIR="./data"
RETENTION_DAYS=7
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="$BACKUP_DIR/chocolate_backup_$TIMESTAMP.tar.gz"

# Crear directorio de backups
mkdir -p "$BACKUP_DIR"

# Guardar mundo antes de backup
echo "Guardando mundo..."
docker exec mc-chocolate-server rcon-cli "save-all" 2>/dev/null || true
sleep 5

# Crear backup
echo "Creando backup: $BACKUP_FILE"
tar -czf "$BACKUP_FILE" -C "$DATA_DIR" world/ world_nether/ world_the_end/ 2>/dev/null || \
tar -czf "$BACKUP_FILE" -C "$DATA_DIR" world/ 2>/dev/null

# Verificar backup
if [ -f "$BACKUP_FILE" ]; then
    SIZE=$(du -h "$BACKUP_FILE" | cut -f1)
    echo "Backup creado: $SIZE"
    
    # Eliminar backups antiguos
    find "$BACKUP_DIR" -name "chocolate_backup_*.tar.gz" -mtime +$RETENTION_DAYS -delete
    echo "Backups antiguos eliminados (>$RETENTION_DAYS dias)"
else
    echo "ERROR: No se pudo crear el backup"
    exit 1
fi
