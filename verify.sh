#!/bin/bash
# =============================================================================
# verify.sh - Verificar que el servidor Minecraft en VPS funciona correctamente
# =============================================================================
# Uso: Editar VPS_HOST y ejecutar ./verify.sh
# =============================================================================

set -euo pipefail

# =============================================================================
# CONFIGURACIÓN - EDITAR ESTAS VARIABLES
# =============================================================================

VPS_HOST="tu-vps.ejemplo.com"
VPS_USER="root"
VPS_PORT="22"
VPS_MINECRAFT_DIR="/opt/minecraft-server"
SERVER_PORT="25565"

# =============================================================================
# NO EDITAR DEBAJO DE ESTA LÍNEA
# =============================================================================

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

PASSED=0
FAILED=0

log_info() { echo -e "${BLUE}[TEST]${NC} $1"; }
log_pass() { echo -e "${GREEN}[PASS]${NC} $1"; PASSED=$((PASSED+1)); }
log_fail() { echo -e "${RED}[FAIL]${NC} $1"; FAILED=$((FAILED+1)); }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }

# Test 1: Contenedor corriendo
test_container_running() {
    log_info "Verificando contenedor..."
    if ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" \
        "docker ps --format '{{.Names}}' | grep -q 'mc-server\|maztech'"; then
        log_pass "Contenedor Minecraft está corriendo"
    else
        log_fail "Contenedor Minecraft NO está corriendo"
    fi
}

# Test 2: Puerto escuchando
test_port_listening() {
    log_info "Verificando puerto ${SERVER_PORT}..."
    if ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" \
        "ss -tlnp | grep -q ':${SERVER_PORT}'"; then
        log_pass "Puerto ${SERVER_PORT} está escuchando"
    else
        log_fail "Puerto ${SERVER_PORT} NO está escuchando"
    fi
}

# Test 3: Logs muestran "Done"
test_server_ready() {
    log_info "Verificando que el servidor está listo..."
    if ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" \
        "docker logs mc-server 2>&1 | grep -q 'Done'"; then
        log_pass "Servidor reporta 'Done' (listo para conexiones)"
    else
        log_warn "Servidor aún no reporta 'Done' (puede estar iniciando)"
    fi
}

# Test 4: Healthcheck
test_healthcheck() {
    log_info "Verificando healthcheck..."
    local health
    health=$(ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" \
        "docker inspect --format='{{.State.Health.Status}}' mc-server 2>/dev/null || echo 'unknown'")
    
    if [ "$health" = "healthy" ]; then
        log_pass "Healthcheck: healthy"
    elif [ "$health" = "starting" ]; then
        log_warn "Healthcheck: starting (servidor iniciando)"
    else
        log_fail "Healthcheck: ${health}"
    fi
}

# Test 5: Recursos del contenedor
test_resources() {
    log_info "Verificando uso de recursos..."
    local stats
    stats=$(ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" \
        "docker stats --no-stream --format 'CPU: {{.CPUPerc}} | RAM: {{.MemUsage}}' mc-server" 2>/dev/null || echo "N/A")
    
    if [ "$stats" != "N/A" ]; then
        log_pass "Recursos: ${stats}"
    else
        log_warn "No se pudieron obtener estadísticas"
    fi
}

# Test 6: Conectividad de red desde local
test_connectivity() {
    log_info "Verificando conectividad de red..."
    if command -v nc >&/dev/null; then
        if nc -z -w5 "${VPS_HOST}" "${SERVER_PORT}" 2>/dev/null; then
            log_pass "Conexión TCP a ${VPS_HOST}:${SERVER_PORT} exitosa"
        else
            log_fail "No se puede conectar a ${VPS_HOST}:${SERVER_PORT}"
            log_warn "Verifica firewall del VPS (ufw/iptables)"
        fi
    else
        log_warn "nc no instalado, saltando test de conectividad"
    fi
}

# Test 7: Ping del servidor Minecraft
test_minecraft_ping() {
    log_info "Verificando respuesta del protocolo Minecraft..."
    if command -v python3 >&/dev/null; then
        python3 << PYEOF
import socket, struct, sys
try:
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.settimeout(5)
    s.connect(("${VPS_HOST}", ${SERVER_PORT}))
    # Handshake packet
    handshake = b'\x10\x00\x00'
    handshake += b'\x09' + b'${VPS_HOST}'.encode()
    handshake += struct.pack('>H', ${SERVER_PORT})
    handshake += b'\x01'
    s.sendall(handshake)
    # Status request
    s.sendall(b'\x01\x00')
    # Read response
    length = s.recv(1)[0]
    data = s.recv(1024)
    if b'{"' in data:
        print("Minecraft server responded with JSON status")
        sys.exit(0)
    sys.exit(1)
except Exception as e:
    print(f"Error: {e}")
    sys.exit(1)
PYEOF
        if [ $? -eq 0 ]; then
            log_pass "Servidor responde al protocolo Minecraft"
        else
            log_warn "No se pudo verificar protocolo Minecraft (puede ser normal)"
        fi
    else
        log_warn "python3 no disponible, saltando test de protocolo"
    fi
}

# Test 8: Espacio en disco
test_disk_space() {
    log_info "Verificando espacio en disco..."
    local disk_usage
    disk_usage=$(ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" \
        "df -h ${VPS_MINECRAFT_DIR} | awk 'NR==2 {print \$5}' | sed 's/%//'")
    
    if [ -n "$disk_usage" ] && [ "$disk_usage" -lt 80 ]; then
        log_pass "Uso de disco: ${disk_usage}% (OK)"
    elif [ -n "$disk_usage" ] && [ "$disk_usage" -lt 90 ]; then
        log_warn "Uso de disco: ${disk_usage}% (alto)"
    else
        log_fail "Uso de disco: ${disk_usage}% (crítico)"
    fi
}

# Test 9: RCON funcional
test_rcon() {
    log_info "Verificando RCON..."
    if ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" \
        "docker exec mc-server rcon-cli list 2>/dev/null | grep -q 'players'"; then
        log_pass "RCON responde correctamente"
    else
        log_warn "RCON no responde (verificar ENABLE_RCON y password)"
    fi
}

# Test 10: Backup automático configurado
test_backups() {
    log_info "Verificando backups..."
    if ssh -p "${VPS_PORT}" "${VPS_USER}@${VPS_HOST}" \
        "ls ${VPS_MINECRAFT_DIR}/data/backups/ 2>/dev/null | grep -q ."; then
        log_pass "Backups automáticos encontrados"
    else
        log_warn "No hay backups aún (se crearán automáticamente)"
    fi
}

# Main
main() {
    echo "====================================================================="
    echo "  🔍 Verificación de Servidor Minecraft en VPS"
    echo "====================================================================="
    echo ""
    
    test_container_running
    test_port_listening
    test_server_ready
    test_healthcheck
    test_resources
    test_connectivity
    test_minecraft_ping
    test_disk_space
    test_rcon
    test_backups
    
    echo ""
    echo "====================================================================="
    echo "  Resultados: ${PASSED} passed, ${FAILED} failed"
    echo "====================================================================="
    
    if [ $FAILED -eq 0 ]; then
        echo -e "${GREEN}✅ Todos los tests pasaron. Servidor listo!${NC}"
        echo ""
        echo "Conecta usando: ${VPS_HOST}:${SERVER_PORT}"
        exit 0
    else
        echo -e "${YELLOW}⚠️  Algunos tests fallaron. Revisa los logs:${NC}"
        echo "  ssh ${VPS_USER}@${VPS_HOST} 'docker compose logs mc-server'"
        exit 1
    fi
}

main "$@"
