# MC Chocolate Edition - Servidor Minecraft

## Descripcion
Servidor Minecraft con el modpack MC Chocolate Edition usando Docker.

## Requisitos

### Hardware recomendado VPS
- **CPU**: 2+ cores
- **RAM**: 8GB minimo (6GB para el servidor)
- **Disco**: 20GB+ SSD

### Software requerido
- Docker
- Docker Compose v2+

## Instalacion rapida

### 1. Obtener API Key de CurseForge (REQUERIDO)
1. Ve a: https://console.curseforge.com/
2. Crea una cuenta / inicia sesion
3. Ve a la seccion "API Keys"
4. Genera una nueva API key
5. Guardala para el paso 3

### 2. Copiar archivos al VPS
```bash
# Desde tu maquina local, copiar la carpeta chocolate-edition/
scp -r chocolate-edition/ root@tu-vps-ip:/opt/minecraft/

# O si prefieres, crear manualmente en el VPS:
mkdir -p /opt/minecraft/chocolate-edition
cd /opt/minecraft/chocolate-edition
```

### 3. Configurar
```bash
cd /opt/minecraft/chocolate-edition

# Editar .env y agregar CF_API_KEY
nano .env
# Modifica: CF_API_KEY=tu-api-key-aqui
```

### 4. Ejecutar setup
```bash
chmod +x setup.sh
./setup.sh
```

### 5. Verificar instalacion
```bash
# Ver logs (tarda en descargar modpack la primera vez)
docker compose logs -f mc-chocolate

# Espera a ver "Done" en los logs
```

## Conexion

- **IP**: `tu-vps-ip`
- **Puerto**: `25566`
- **URL**: `tu-vps-ip:25566`

## Comandos utiles

```bash
# Ver estado
docker compose ps

# Ver logs en tiempo real
docker compose logs -f mc-chocolate

# Ejecutar comando en el servidor
docker exec mc-chocolate-server rcon-cli "list"
docker exec mc-chocolate-server rcon-cli "op NombreJugador"

# Detener servidor
docker compose down

# Reiniciar
docker compose restart

# Backup manual
./backup.sh

# Ver uso de recursos
docker stats mc-chocolate-server
```

## Estructura de archivos

```
chocolate-edition/
├── docker-compose.yml      # Configuracion Docker
├── .env                    # Variables de entorno (no compartir)
├── .env.example            # Plantilla de variables
├── setup.sh                # Script de instalacion
├── backup.sh               # Script de backup
├── secrets/                # Contrasenas (seguro)
│   └── rcon_password.txt
├── data/                   # Mundo, mods, configs
│   ├── world/
│   ├── mods/
│   └── config/
├── backups/                # Backups automaticos
└── logs/                   # Logs del servidor
```

## Troubleshooting

### El servidor no inicia
```bash
# Ver errores
docker compose logs mc-chocolate --tail 100

# Verificar API key
cat .env | grep CF_API_KEY

# Reiniciar limpio
docker compose down
docker compose up -d
```

### Problemas de permisos
```bash
# Fix permisos
sudo chown -R 1000:1000 ./data
sudo chmod -R 755 ./data
```

### Out of Memory
- Aumenta MEMORY en docker-compose.yml
- Asegurate de tener swap configurado:
```bash
sudo fallocate -l 4G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
```

## Seguridad

- Puerto 25566 expuesto (diferente al Cobblemon en 25565)
- RCON protegido con contrasena aleatoria
- Backups automaticos cada 6 horas (configurar cron)
- Firewall UFW configurado

## Actualizaciones

Para actualizar el modpack:
```bash
docker compose down
# Opcional: backup antes
cd data && rm -rf mods/* config/* && cd ..
docker compose pull
docker compose up -d
```

## Soporte

- Documentacion oficial: https://github.com/itzg/docker-minecraft-server
- Discord: https://discord.gg/D5f5ktu
