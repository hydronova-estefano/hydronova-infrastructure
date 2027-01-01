# Smart Hydroponic Backbone

Este repositorio contiene la orquestación y configuración de despliegue. Los
servicios de aplicación viven en repositorios independientes y se mantienen
como carpetas hermanas del checkout de infraestructura.

El Compose general conserva el flujo local completo. Para el VPS con repositorios
separados y sin los frontends en disco, usa `docker-compose.vps.yml` y el script
`deploy-vps.sh`.

## Configuración local completa

El Compose general carga el archivo `.env` ubicado en la carpeta del proyecto.
Ese archivo contiene configuración local y secretos, y debe quedar excluido de
Git. `.env.example` documenta las variables sin publicar sus valores.

Para preparar otro equipo:

```powershell
Copy-Item .env.example .env
# Completa los valores vacíos en .env.
docker compose config
docker compose up --build -d
```

El gateway queda disponible localmente en `http://localhost:8080`. Para una
ejecución local con Cloudflared y puertos de desarrollo, usa el Compose local:

```powershell
docker compose -f docker-compose.local.yml up --build -d
```

Los servicios con Compose propio también pueden ejecutarse de forma
independiente. Por ejemplo, DeviceService puede reutilizar el `.env` raíz o
tener uno propio. En ambos casos, los secretos reales permanecen fuera de Git.

Las variables `VITE_*` y `EXPO_PUBLIC_*` son configuración pública incluida
en el bundle. No deben contener contraseñas ni API keys.

El gateway usa `AUTH_MODE=Clerk` en el Compose general. Valida los session
tokens enviados por mobile y FrontendUserSPA, y deriva `ownerUserId` del claim
firmado `sub`. `CLERK_AUTHORITY` es obligatorio. `CLERK_AUDIENCE` y la
validación de `azp` son opcionales para los session tokens predeterminados de
Clerk.

El firmware ESP32 no consume variables de Docker. Sus credenciales se
aprovisionan por BLE o mediante su configuración local ignorada.

El simulador `python-fake-esp32` tampoco forma parte del Compose. Mantiene su
propia configuración local fuera de Git.

## Despliegue del VPS

La carpeta del VPS debe tener esta disposición:

```text
prod/
  .env
  hydronova-infrastructure/
  hydronova-api-gateway/
  hydronova-device-service/
  hydronova-telemetry-service/
  hydronova-telemetry-worker/
```

El archivo `.env` vive en `prod/.env`, fuera de Git. El Compose para VPS usa
contextos relativos a `hydronova-infrastructure` y monta el directorio existente
`prod/postgres` como almacenamiento de PostgreSQL. Así reutiliza los datos que ya
estaban en el VPS.

El Compose de VPS despliega PostgreSQL, DeviceService, TelemetryService, el API
Gateway, el worker horario y Caddy. No construye los frontends, porque se alojan
en Azure Static Web Apps. Caddy reenvía las rutas públicas al gateway. El ESP32
usa una API key propia como Bearer token, sin iniciar sesión con Clerk.

Caddy escucha en los puertos 80 y 443. El API Gateway queda detrás de Caddy.
Para HTTPS en la IP pública del VPS, Caddy solicita un certificado ACME de
perfil `shortlived`, que dura unos seis días y se renueva automáticamente.
Define `CADDY_PUBLIC_IP` en `prod/.env` y permite 80/tcp y 443/tcp en el
firewall del VPS y del proveedor. La telemetría de ESP32 entra por
`POST /api/v1/telemetry` en el gateway. El puerto 8081 ya no se publica ni
expone TelemetryService directamente.
Una vez que esta actualización esté disponible en GitHub, actualiza por primera
vez el checkout de infraestructura y ejecuta el script:

```bash
cd ~/srv/hydronova/prod/hydronova-infrastructure
git remote set-url origin git@github.com:hydronova-estefano/hydronova-infrastructure.git
git pull --ff-only origin main
bash deploy-vps.sh
```

Antes de ejecutar el despliegue, agrega al `.env` existente la IP pública y los
orígenes HTTPS reales de Azure Static Web Apps:

```env
CADDY_PUBLIC_IP=13.140.72.141
GATEWAY_CORS_ORIGIN_0=https://proud-mud-004ee1d10.5.azurestaticapps.net
GATEWAY_CORS_ORIGIN_1=https://icy-river-0d1a8ce10.6.azurestaticapps.net
CORS_ALLOWED_ORIGINS=
```

El origen del portal admin debe coincidir exactamente con el dominio que muestra Azure Static Web Apps. El origen conocido del portal admin es `https://icy-river-0d1a8ce10.6.azurestaticapps.net`. En producción deja `CORS_ALLOWED_ORIGINS` vacío. No uses `*`, porque el gateway lo interpreta como permiso para cualquier origen.

El panel admin usa Clerk por separado desde el mismo gateway. El gateway consulta la lista de usuarios de Clerk mediante su Backend API. Agrega `CLERK_SECRET_KEY` al archivo `prod/.env` usando la secret key de la misma instancia Clerk que usa el panel. Esta clave es exclusivamente del servidor y nunca debe estar en una variable `VITE_*` ni en Azure Static Web Apps. En Clerk, configura el claim de sesión `role` con `{{user.public_metadata.role}}` y asigna `{"role":"admin"}` en `publicMetadata` únicamente a las cuentas administradoras. El gateway solo inyecta el secreto interno de DeviceService cuando valida ese claim. El workflow de despliegue del repo admin ya usa la misma publishable key de la instancia Clerk que el portal cliente. Nunca agregues la contraseña administrativa al frontend ni a variables `VITE_*`.

El script usa el nombre de proyecto Compose `prod` para reconciliar los
contenedores existentes bajo ese proyecto. Con `--remove-orphans` retira los
servicios que ya no están en el Compose VPS, incluido Cloudflared y frontends
locales. No ejecuta `down -v` ni elimina `prod/postgres`. El volumen
`hydronova-infrastructure_postgres_data` creado por el intento anterior queda
sin uso.
En las siguientes actualizaciones basta con volver a ejecutar
`bash deploy-vps.sh`. El script:

- convierte los remotos `origin` de los repos de servicios a SSH y luego los
  actualiza mediante `git pull --ff-only`;
- usa el proyecto Compose `prod` para reemplazar el stack existente y elimina
  servicios huérfanos sin borrar los volúmenes;
- inicia Caddy en vez de Cloudflared;
- se detiene si encuentra cambios locales en archivos versionados de los
  servicios;
- permite conservar un cambio local en `docker-compose.local.yml`, ya que el
  despliegue usa `docker-compose.vps.yml`;
- usa `prod/.env` sin copiarlo al repositorio;
- valida el Compose, construye servicios desde sus repos y actualiza los
  contenedores sin eliminar volúmenes.

La base de datos permanece en el volumen `postgres_data`. No ejecutes
`docker compose down -v` durante una actualización. Las migraciones EF Core
existentes se aplican cuando los servicios correspondientes arrancan.

La primera vez, el checkout de infraestructura debe cambiarse a SSH con el
comando anterior, porque el script nuevo todavía no está disponible antes de
ese primer pull. La llave SSH pública del VPS debe estar agregada a una cuenta
de GitHub con acceso de lectura a todos estos repositorios.

En las siguientes ejecuciones, el script ajusta automáticamente los remotos
`origin` de los repos hermanos a SSH. Los repos de aplicación deben tener su
rama de despliegue configurada con un upstream Git, normalmente `origin/main`.
El script usa esa configuración y solo permite actualizaciones fast-forward.
