# Smart Hydroponic Backbone

Este repositorio contiene la orquestación local. Cada carpeta de aplicación se
publica como un repositorio independiente y debe clonarse como carpeta hermana
con el nombre indicado en el `docker-compose.yml` para conservar sus contextos
de compilación.

## Configuración local completa

El `docker-compose.yml` raíz carga automáticamente el archivo `.env` ubicado
en esta carpeta. Este archivo contiene configuración local y secretos, y está
excluido de Git. `.env.example` documenta todas las variables requeridas sin
publicar sus valores.

Para preparar otro equipo:

```powershell
Copy-Item .env.example .env
# Completa los valores vacíos en .env.
docker compose config
docker compose up --build -d
```

El Compose falla de forma explícita si falta una credencial obligatoria.
Actualmente los tres valores de contraseña de base de datos deben coincidir
porque todos los servicios utilizan el mismo usuario PostgreSQL. Cuando se
creen roles separados, podrán administrarse de forma independiente.

## Ejecutar un proyecto de forma independiente

Los servicios con Compose propio aceptan dos modalidades:

1. Reutilizar la configuración local de esta carpeta:

   ```powershell
   cd DeviceService
   docker compose --env-file ..\.env up --build
   ```

2. Crear un `.env` exclusivo para el proyecto:

   ```powershell
   cd DeviceService
   Copy-Item .env.example .env
   # Completa los valores vacíos y ejecuta Docker Compose.
   docker compose up --build
   ```

Los archivos `.env.example` son contratos de configuración y sí pueden
versionarse. Los `.env` con valores reales nunca deben añadirse a Git.

Los frontends y la aplicación móvil ya incluyen sus propios ejemplos. Las
variables `VITE_*` y `EXPO_PUBLIC_*` son configuración pública incluida en el
bundle y no deben utilizarse para contraseñas o API keys.

El firmware ESP32 no consume variables de Docker. Sus credenciales se
aprovisionan por BLE o mediante su configuración local ignorada.

El simulador `python-fake-esp32` tampoco forma parte del Compose raíz. Mantiene
su propia configuración en `python-fake-esp32/.env`, creada a partir de su
`.env.example`, para que pueda ejecutarse y probarse de manera independiente.
