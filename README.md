# Srv-Minecraft-1.21.1-ModPack-Pokemon

Servidor de Minecraft **1.21.1 (Fabric)** con el modpack de Pokémon **Cobbleverse/Cobblemon**, empaquetado con Docker. Incluye configuración para correr en local (Mac) con túnel de [Playit.gg](https://playit.gg) y variantes para VPS.

## Contenido del repositorio

| Archivo / carpeta | Descripción |
|---|---|
| `docker-compose.yml` | Setup local con modpack de Modrinth + túnel Playit |
| `docker-compose.local.yml` | Setup local usando los mods ya descargados en `data/mods` |
| `docker-compose.vps.yml` | Variante para VPS Linux (volumen dedicado, healthcheck, RCON local) |
| `docker-compose.secure.yml` | Variante con hardening (no-root, read-only, cap_drop) |
| `.env.template` | Plantilla de variables de entorno — copiar a `.env` y llenar |
| `backup-local.sh` / `verify.sh` / `migrate.sh` | Backup, verificación y migración a VPS |
| `scripts/hardening-setup.sh` | Hardening de VPS nuevo (firewall, fail2ban, Docker) |
| `chocolate-edition/` | Segundo servidor (modpack CurseForge) con sus propios scripts |
| `AUDITORIA-SEGURIDAD.md`, `DOCKER_GUIA.md`, `MIGRACION_VPS.md` | Documentación |

## Uso rápido

```bash
# 1. Configurar secretos (NUNCA commitear el .env real)
cp .env.template .env
#    - PLAYIT_SECRET_KEY: clave desde https://playit.gg
#    - RCON_PASSWORD: genera una con `openssl rand -base64 32`

# 2. Arrancar en local con los mods ya existentes
docker compose -f docker-compose.local.yml up -d

# 3. Ver logs / parar
docker compose -f docker-compose.local.yml logs -f mc-server
docker compose -f docker-compose.local.yml down
```

## Qué NO está en este repo

Por seguridad y peso, este repositorio **no incluye** el mundo, los mods (`.jar`), datos de jugadores, logs, backups ni ningún secreto — todo eso vive solo en `data/` y `backups/` en la máquina local, excluido vía `.gitignore`.
