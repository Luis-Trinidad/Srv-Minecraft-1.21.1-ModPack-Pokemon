# 🐳 Guía de Docker para tu Servidor Minecraft

## 📍 Ubicación de tu servidor

```
~/minecraft-server
```

**IMPORTANTE:** Siempre ejecuta los comandos desde esta carpeta.

---

## 🚀 Comandos Básicos

### Iniciar el servidor

| Escenario                        | Comando         
                 |
| -------------------------------- | -------------------------------- |
| **Solo Minecraft (LAN)**         | `docker compose up -d mc-server` |
| **Minecraft + Túnel (Internet)** | `docker compose up -d`           |

### Apagar el servidor

| Escenario                | Comando                     |
| ------------------------ | --------------------------- |
| **Apagar todo**          | `docker compose down`       |
| **Solo apagar el túnel** | `docker stop playit-tunnel` |

### Ver estado

| Acción                            | Comando        |
| --------------------------------- | -------------- |
| **Ver contenedores activos**      | `docker ps`    |
| **Ver todos (incluso apagados)**  | `docker ps -a` |
| **Ver uso de recursos (CPU/RAM)** | `docker stats` |

### Ver logs (muy útil para debugear)

| Acción                    | Comando                                        |
| ------------------------- | ---------------------------------------------- |
| **Ver últimas 50 líneas** | `docker logs maztech-cobblemon-1.21 --tail 50` |
| **Ver logs en vivo**      | `docker logs -f maztech-cobblemon-1.21`        |
| **Ver logs del túnel**    | `docker logs playit-tunnel --tail 50`          |

> 💡 Para salir de los logs en vivo, presiona `Ctrl + C`

### Reiniciar

| Acción                 | Comando                                 |
| ---------------------- | --------------------------------------- |
| **Reiniciar servidor** | `docker restart maztech-cobblemon-1.21` |
| **Reiniciar túnel**    | `docker restart playit-tunnel`          |
| **Reiniciar todo**     | `docker compose restart`                |

---

## 🎮 Comandos de Minecraft (desde la consola)

Puedes ejecutar comandos de Minecraft sin entrar al juego:

```bash
docker exec maztech-cobblemon-1.21 rcon-cli "<comando>"
```

### Ejemplos útiles:

| Acción                   | Comando completo                                                       |
| ------------------------ | ---------------------------------------------------------------------- |
| **Ver jugadores online** | `docker exec maztech-cobblemon-1.21 rcon-cli "list"`                   |
| **Dar OP a alguien**     | `docker exec maztech-cobblemon-1.21 rcon-cli "op NombreJugador"`       |
| **Teletransportar**      | `docker exec maztech-cobblemon-1.21 rcon-cli "tp NombreJugador X Y Z"` |
| **Cambiar clima**        | `docker exec maztech-cobblemon-1.21 rcon-cli "weather clear"`          |
| **Guardar el mundo**     | `docker exec maztech-cobblemon-1.21 rcon-cli "save-all"`               |

---

## 🌐 Conexión al servidor

### Modo LAN (misma casa/WiFi)

- **Tú (el host):** `localhost` o `127.0.0.1`
- **Amigos en tu casa:** Tu IP local (ej: `192.168.101.227`)

Para ver tu IP local:

```bash
ipconfig getifaddr en0
```

### Modo Internet (con túnel Playit)

- Usa la dirección que te da Playit.gg (ej: `tu-server.playit.gg`)

---

## 🔧 Solución de problemas

### El servidor no inicia

```bash
# Ver qué está pasando
docker logs maztech-cobblemon-1.21 --tail 100

# Reiniciar desde cero
docker compose down
docker compose up -d
```

### No puedo conectarme

1. Verifica que el servidor esté corriendo: `docker ps`
2. Busca la línea `Done` en los logs (significa que está listo)
3. Verifica el puerto: `docker ps` debe mostrar `0.0.0.0:25565->25565/tcp`

### El servidor va lento

```bash
# Ver uso de recursos
docker stats --no-stream

# Si la RAM está al 100%, considera aumentar MEMORY en docker-compose.yml
```

---

## 📁 Archivos importantes

| Archivo/Carpeta      | ¿Qué es?                              |
| -------------------- | ------------------------------------- |
| `docker-compose.yml` | Configuración principal del servidor  |
| `data/`              | Tu mundo, mods, configs (¡no borrar!) |
| `data/mods/`         | Los mods instalados                   |
| `data/config/`       | Configuración de mods                 |
| `data/world/`        | Tu mundo de Minecraft                 |

---

## 💡 Tips

1. **Siempre guarda antes de apagar:**

   ```bash
   docker exec maztech-cobblemon-1.21 rcon-cli "save-all"
   docker compose down
   ```

2. **Para hacer backup del mundo:**

   ```bash
   cp -r data/world data/world-backup-$(date +%Y%m%d)
   ```

3. **Si algo se rompe, reinicia limpio:**
   ```bash
   docker compose down
   docker compose up -d
   ```

---

## 🎓 Conceptos de Docker

| Término                | Significado                                                |
| ---------------------- | ---------------------------------------------------------- |
| **Imagen**             | La "plantilla" del servidor (como un instalador)           |
| **Contenedor**         | Una instancia corriendo de esa imagen (tu servidor activo) |
| **Volume**             | Carpeta compartida entre tu Mac y el contenedor (`./data`) |
| **Port**               | Puerto de red (25565 = Minecraft)                          |
| **docker-compose.yml** | Archivo que define cómo crear los contenedores             |

---

¡Listo! Con esto puedes manejar tu servidor como un pro 🤠🍤
