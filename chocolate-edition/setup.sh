#!/bin/bash
# ============================================
# Script de setup para MC Chocolate Edition
# Usando archivos locales del modpack
# ============================================

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Setup MC Chocolate Edition Server${NC}"
echo -e "${GREEN}  v1.9.3 - Forge 43.5.0 - 351 Mods${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

if [ ! -f "docker-compose.yml" ]; then
    echo -e "${RED}ERROR: No se encuentra docker-compose.yml${NC}"
    exit 1
fi

# Crear estructura de directorios
echo -e "${YELLOW}[1/6] Creando directorios...${NC}"
mkdir -p data
mkdir -p secrets
mkdir -p backups
chmod 700 secrets

# Generar contrasena RCON
echo -e "${YELLOW}[2/6] Generando contrasena RCON...${NC}"
if [ ! -f secrets/rcon_password.txt ]; then
    openssl rand -base64 32 > secrets/rcon_password.txt
    chmod 600 secrets/rcon_password.txt
    echo -e "${GREEN}  Contrasena RCON generada${NC}"
fi

# Verificar que los mods existen
echo -e "${YELLOW}[3/6] Verificando archivos del modpack...${NC}"
if [ ! -d "data/mods" ] || [ -z "$(ls -A data/mods 2>/dev/null)" ]; then
    echo -e "${RED}  ERROR: No se encuentran mods en data/mods/${NC}"
    echo -e "${YELLOW}  Copia los mods, config, scripts y kubejs primero${NC}"
    exit 1
fi

MOD_COUNT=$(ls data/mods/*.jar 2>/dev/null | wc -l)
echo -e "${GREEN}  Mods encontrados: $MOD_COUNT${NC}"

# Verificar Docker
echo -e "${YELLOW}[4/6] Verificando Docker...${NC}"
if ! command -v docker &> /dev/null; then
    echo -e "${RED}  ERROR: Docker no esta instalado${NC}"
    exit 1
fi

if ! docker compose version &> /dev/null; then
    echo -e "${RED}  ERROR: Docker Compose no esta instalado${NC}"
    exit 1
fi

echo -e "${GREEN}  Docker OK${NC}"

# Firewall
echo -e "${YELLOW}[5/6] Configurando firewall...${NC}"
if command -v ufw &> /dev/null; then
    sudo ufw allow 25566/tcp comment 'MC Chocolate Edition'
    sudo ufw allow 25566/udp comment 'MC Chocolate Edition Query'
    echo -e "${GREEN}  Puerto 25566 abierto${NC}"
else
    echo -e "${YELLOW}  UFW no instalado${NC}"
fi

# Iniciar servidor
echo -e "${YELLOW}[6/6] Iniciando servidor...${NC}"
echo -e "${YELLOW}  Esto puede tardar 5-10 minutos la primera vez...${NC}"
docker compose pull
docker compose up -d

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Servidor iniciado!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "Comandos utiles:"
echo -e "  ${YELLOW}Ver logs:${NC}     docker compose logs -f mc-chocolate"
echo -e "  ${YELLOW}Estado:${NC}       docker compose ps"
echo -e "  ${YELLOW}Detener:${NC}      docker compose down"
echo -e "  ${YELLOW}Reiniciar:${NC}    docker compose restart"
echo ""
echo -e "${YELLOW}IMPORTANTE:${NC}"
echo -e "Espera a ver '${GREEN}Done!${NC}' en los logs antes de conectarte"
echo ""
SERVER_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
echo -e "Para conectarte: ${GREEN}${SERVER_IP:-tu-vps-ip}:25566${NC}"
echo ""
