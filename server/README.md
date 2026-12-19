# FlowNexus Global Knowledge API

Servicio central para conocimiento general compartido e investigación web. La API no recibe ni almacena conversaciones, historiales, nombres, identificadores de usuario ni archivos privados.

## Componentes

- \`GET /research/search?q=...\`: búsqueda web centralizada vía DuckDuckGo HTML. Devuelve título, fragmento y URL; no garantiza veracidad ni lectura completa de las páginas.
- \`global_knowledge\`: afirmaciones, resúmenes, categoría, idioma, fuentes y estado editorial.
- \`pending\`: propuesta pendiente; no aparece en búsquedas públicas.
- \`approved\`: conocimiento revisado, visible para todos los clientes.
- \`rejected\`: propuesta descartada.
- Huella SHA-256 de la afirmación normalizada para bloquear duplicados exactos.

El MVP requiere aprobación administrativa antes de publicar. La búsqueda web no crea ni aprueba conocimiento automáticamente. Esto evita convertir páginas manipuladas, spam o datos personales en conocimiento compartido.

## Ejecutar localmente

\`\`\`bash
cd server
python -m venv .venv
pip install -r requirements.txt
export FLOWNEXUS_ADMIN_TOKEN="$(python -c 'import secrets; print(secrets.token_urlsafe(48))')"
uvicorn app.main:app --host 127.0.0.1 --port 8000
\`\`\`

Comprobar \`GET /health\`. En desarrollo, la documentación está en \`/docs\`.

## Base de datos

Por defecto usa SQLite local para desarrollo. Para un servicio compartido en producción, configura PostgreSQL mediante \`DATABASE_URL\`, por ejemplo:

\`postgresql+psycopg://usuario:clave@host:5432/flownexus\`

Configura \`FLOWNEXUS_ADMIN_TOKEN\` como secreto de entorno del proveedor. No lo guardes en Git ni dentro del APK. El endpoint de escritura exige Bearer token y no debe exponerse a clientes móviles.

## API de conocimiento

- \`GET /knowledge?q=consulta&language=es&limit=10\`: solo devuelve elementos aprobados.
- \`POST /knowledge/candidates\`: registra una propuesta pendiente; requiere token administrativo.
- \`GET /admin/candidates\`: lista propuestas pendientes; requiere token.
- \`POST /admin/candidates/{id}/approve\`: aprueba una propuesta; requiere token.
- \`POST /admin/candidates/{id}/reject\`: rechaza una propuesta; requiere token.

Las propuestas exigen afirmación, resumen y al menos una URL HTTP(S). Las URL son referencias, no prueba automática de veracidad: el revisor debe abrirlas y contrastar su contenido antes de aprobar.

## Conectar Android

Compila con la URL HTTPS de la API:

\`\`\`bash
flutter build apk --release --dart-define=FLOWNEXUS_KNOWLEDGE_API=https://TU-DOMINIO --dart-define=FLOWNEXUS_RESEARCH_API=https://TU-DOMINIO
\`\`\`

La app consulta solo el texto del mensaje actual. Nunca transmite el historial privado. Si no se define \`FLOWNEXUS_RESEARCH_API\`, usa el buscador público directamente desde el dispositivo.

## Despliegue real

Construye la imagen con \`docker build -t flownexus-knowledge server\` y despliega el contenedor en un servicio HTTPS con volumen persistente o PostgreSQL administrado. Establece \`DATABASE_URL\`, \`FLOWNEXUS_ENV=production\` y \`FLOWNEXUS_ADMIN_TOKEN\` en el panel de secretos. El repositorio por sí solo no aloja ni activa el servicio. Añade límites de tráfico en el proxy del despliegue para proteger el endpoint público de búsqueda.

## Pruebas

Desde \`server/\`: \`pip install -r requirements.txt pytest httpx\` y \`pytest -q\`.
