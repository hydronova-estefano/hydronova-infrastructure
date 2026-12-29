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
Gateway, el worker horario y Cloudflared. No construye los frontends, porque no
están en la estructura de carpetas actual del VPS.

Una vez que esta actualización esté disponible en GitHub, actualiza por primera
vez el checkout de infraestructura y ejecuta el script:

```bash
cd ~/srv/hydronova/prod/hydronova-infrastructure
git remote set-url origin git@github.com:hydronova-estefano/hydronova-infrastructure.git
git pull --ff-only origin main
bash deploy-vps.sh
```

En una instalación que ya tenga un contenedor PostgreSQL llamado
`hydroponics-postgres`, primero actualiza el checkout para recibir el Compose
que monta `../postgres`, y luego detén y elimina solo el contenedor antiguo.
Los datos permanecen en el directorio montado `prod/postgres`:

```bash
cd ~/srv/hydronova/prod/hydronova-infrastructure
git pull --ff-only origin main
docker stop hydroponics-postgres
docker rm hydroponics-postgres
bash ./deploy-vps.sh
```

No elimines `~/srv/hydronova/prod/postgres`. El volumen Docker
`hydronova-infrastructure_postgres_data` creado por un intento anterior queda
sin uso y se puede dejar ahí.

En las siguientes actualizaciones basta con volver a ejecutar
`bash deploy-vps.sh`. El script:

- convierte los remotos `origin` de los repos de servicios a SSH y luego los
  actualiza mediante `git pull --ff-only`;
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
