#!/bin/bash
# ============================================
# Empaquetar y transferir modpack al VPS
# ============================================

set -e

VPS_IP="tu-vps-ip"   # <-- Reemplazar por la IP real antes de usar (no commitear la real)
VPS_USER="root"
LOCAL_INSTANCE="$HOME/Documents/curseforge/minecraft/Instances/Chocolate Edition Minecraft"
REMOTE_DIR="/opt/minecraft/chocolate-edition"

echo "========================================"
echo "  Preparando Chocolate Edition v1.9.3"
echo "========================================"
echo ""

# Verificar que existe la instancia
if [ ! -d "$LOCAL_INSTANCE" ]; then
    echo "ERROR: No se encuentra la instancia en:"
    echo "$LOCAL_INSTANCE"
    exit 1
fi

# Cambiar al directorio donde vive este script (independiente del usuario)
cd "$(dirname "$0")"

# Crear directorio data si no existe
mkdir -p data

# Copiar archivos del modpack
echo "[1/4] Copiando mods (351 archivos)..."
cp -r "$LOCAL_INSTANCE/mods" data/

echo "[2/4] Copiando configuraciones..."
cp -r "$LOCAL_INSTANCE/config" data/

echo "[3/4] Copiando scripts y kubejs..."
cp -r "$LOCAL_INSTANCE/scripts" data/ 2>/dev/null || true
cp -r "$LOCAL_INSTANCE/kubejs" data/ 2>/dev/null || true

echo "[4/4] Copiando resourcepacks..."
cp -r "$LOCAL_INSTANCE/resourcepacks" data/ 2>/dev/null || true

# Contar archivos
MOD_COUNT=$(ls data/mods/*.jar 2>/dev/null | wc -l)
echo ""
echo "Mods copiados: $MOD_COUNT"
echo ""

# Transferir al VPS
echo "========================================"
echo "  Transfiriendo al VPS ($VPS_IP)"
echo "========================================"
echo ""

echo "Creando directorio remoto..."
ssh $VPS_USER@$VPS_IP "mkdir -p $REMOTE_DIR"

echo "Transfiriendo archivos..."
scp -r docker-compose.yml setup.sh backup.sh secrets data $VPS_USER@$VPS_IP:$REMOTE_DIR/

echo ""
echo "========================================"
echo "  Transferencia completa!"
echo "========================================"
echo ""
echo "Para iniciar el servidor en el VPS:"
echo "  ssh $VPS_USER@$VPS_IP"
echo "  cd $REMOTE_DIR"
echo "  chmod +x setup.sh"
echo "  ./setup.sh"
echo ""
