# FlowNexus Global Knowledge API

Servicio central para conocimiento general compartido e investigación web. La API no recibe ni almacena conversaciones, historiales, nombres, identificadores de usuario ni archivos privados.

## Componentes

- `GET /health`: comprueba que la API y la conexión a la base de datos están disponibles.
- `GET /research/search?q=...`: búsqueda web vía DuckDuckGo HTML. Devuelve título, fragmento y URL; no garantiza veracidad ni lectura completa de las páginas.
- `global_knowledge`: afirmaciones, resúmenes, categoría, idioma, fuentes y estado editorial.
- `pending`: propuesta pendiente; no aparece en búsquedas públicas.
- `approved`: conocimiento revisado, visible para todos los clientes.
- `rejected`: propuesta descartada.

El MVP requiere aprobación administrativa antes de publicar. La búsqueda web no crea ni aprueba conocimiento automáticamente. Esto evita convertir páginas manipuladas, spam o datos personales en conocimiento compartido.

## Ejecutar localmente

```bash
cd server
python -m venv .venv
pip install -r requirements.txt
export FLOWNEXUS_ADMIN_TOKEN="$(python -c 'import secrets; print(secrets.token_urlsafe(48))')"
uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Comprobar `GET /health`. En desarrollo, la documentación está en `/docs`.

## Base de datos

Por defecto usa SQLite local para desarrollo. Para un servicio compartido configura PostgreSQL mediante `DATABASE_URL`. Se normalizan las URLs `postgres://` y `postgresql://` para utilizar el driver psycopg v3 instalado por este proyecto.

Ejemplo:

```
postgresql+psycopg://usuario:clave@host:5432/flownexus
```

Configura `FLOWNEXUS_ADMIN_TOKEN` como secreto de entorno del proveedor. No lo guardes en Git ni dentro del APK. Los endpoints de escritura y moderación requieren Bearer token y no deben exponerse a clientes móviles.

## Despliegue de prueba en Render

El repositorio incluye `render.yaml` para crear el servicio Docker, PostgreSQL y secretos generados:

1. Inicia sesión en Render y abre **New → Blueprint**.
2. Conecta el repositorio `Darvispolanco/FlowNexus-IA` y selecciona la rama `beta/neural-foundation`.
3. Revisa los recursos detectados y confirma **Deploy Blueprint**.
4. Cuando el despliegue termine, abre la URL HTTPS `onrender.com` asignada y verifica `/health`. Debe responder con `status: ok` y `database: ok`.

**Importante sobre el nivel gratuito:** Render suspende servicios web inactivos y el servicio puede tardar aproximadamente un minuto en reactivarse. Su PostgreSQL gratuito expira a los 30 días, tiene límite de 1 GB y no incluye copias de seguridad. Esta configuración sirve para validar el despliegue, no para almacenar permanentemente el conocimiento de usuarios. Antes de una beta con usuarios reales, migra la base de datos a un plan persistente con copias de seguridad. No se configura ningún plan de pago automáticamente.

El token administrativo se genera como secreto en Render. Consérvalo en el panel seguro del proveedor; nunca lo incorpores a la APK.

## API de conocimiento

- `GET /knowledge?q=consulta&language=es&limit=10`: solo devuelve elementos aprobados.
- `POST /knowledge/candidates`: registra una propuesta pendiente; requiere token administrativo.
- `GET /admin/candidates`: lista propuestas pendientes; requiere token.
- `POST /admin/candidates/{id}/approve`: aprueba una propuesta; requiere token.
- `POST /admin/candidates/{id}/reject`: rechaza una propuesta; requiere token.

Las propuestas exigen afirmación, resumen y al menos una URL HTTP(S). Las URL son referencias, no prueba automática de veracidad: el revisor debe abrirlas y contrastar su contenido antes de aprobar.

## Conectar Android

Compila con la URL HTTPS de la API:

```bash
flutter build apk --release \
  --dart-define=FLOWNEXUS_KNOWLEDGE_API=https://TU-DOMINIO \
  --dart-define=FLOWNEXUS_RESEARCH_API=https://TU-DOMINIO
```

La app consulta solo el texto del mensaje actual. Nunca transmite el historial privado. Si no se define `FLOWNEXUS_RESEARCH_API`, usa el buscador público directamente desde el dispositivo.

## Seguridad y operación

- Mantén el token administrativo solo en secretos del servidor.
- Aplica límites de tráfico en el proxy para proteger la búsqueda pública.
- No guardes páginas completas protegidas por copyright; conserva metadatos, citas breves y resúmenes propios.
- Revisa procedencia, licencia, privacidad y exactitud antes de aprobar contenido.
- Configura alertas, copias de seguridad y migraciones antes de uso persistente.

## Pruebas

Desde `server/`:

```bash
pip install -r requirements.txt
pytest -q
```

## Migración futura a Neon (PostgreSQL gratuito)

Neon es el destino recomendado para sustituir el PostgreSQL temporal de Render antes de incorporar usuarios reales. Su plan Free vigente incluye 1 GB de PostgreSQL por proyecto, 100 CU-horas de cómputo al mes, 5 GB de transferencia pública mensual y suspensión automática del cómputo tras 5 minutos de inactividad. Es suficiente para una beta pequeña y de bajo tráfico, pero no ofrece disponibilidad garantizada y puede provocar una pausa al reactivarse. Consulta los límites vigentes en https://neon.com/docs/introduction/plans.

La migración debe hacerse con una ventana controlada y sin borrar la base de Render hasta verificar los datos:

1. Crear un proyecto PostgreSQL en Neon, región cercana a Oregon si está disponible.
2. Copiar la cadena de conexión pooled de Neon y confirmar que exige TLS (sslmode=require). No publicar ni enviar esa cadena por el repositorio o el chat.
3. Configurar en Render el secreto DATABASE_URL con la cadena de Neon. El backend ya normaliza URLs PostgreSQL para el driver psycopg v3.
4. Ejecutar una migración de esquema y copiar los registros existentes; no basta con cambiar la URL. Para la beta inicial, verificar el número de registros y una lectura/escritura de prueba.
5. Reiniciar/desplegar la API y comprobar /health, /knowledge y los registros aprobados.
6. Mantener la base anterior intacta como respaldo hasta completar las verificaciones. Solo después decidir cuándo retirarla.

No se debe introducir una contraseña de Neon en GitHub, en la APK ni en variables --dart-define. La conexión se configura únicamente como secreto del servicio Render. La migración no se ejecuta hasta disponer del proyecto y de su cadena de conexión privada.
