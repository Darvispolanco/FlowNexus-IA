# FlowNexus Global Knowledge API

Servicio central para conocimiento general compartido e investigación web. La API no recibe ni almacena conversaciones, historiales, nombres, identificadores de usuario ni archivos privados.

## Componentes

- `GET /health`: comprueba que la API y la conexión a la base de datos están disponibles.
- `GET /research/search?q=...`: búsqueda web vía DuckDuckGo HTML. Devuelve título, fragmento y URL.
- `POST /research/inspect`: descarga y extrae texto de páginas HTTPS públicas, calcula señales de calidad y contraste entre dominios independientes.
- `POST /research/verify`: registra una investigación como pendiente o la publica si supera el umbral y `FLOWNEXUS_AUTO_PUBLISH=true`.
- `global_knowledge`: afirmaciones, resúmenes, categoría, idioma, fuentes y estado editorial.
- `pending`: propuesta pendiente; no aparece en búsquedas públicas.
- `approved`: conocimiento revisado, visible para todos los clientes.
- `rejected`: propuesta descartada.

La inspección extrae texto de páginas HTML públicas (hasta 24.000 caracteres por fuente), elimina elementos de navegación y rechaza hosts no públicos, redirecciones no HTTPS y archivos que no sean HTML. No almacena el texto completo extraído: conserva afirmación, resumen y URLs.

El verificador calcula señales heurísticas: HTTPS, tipo de dominio, autor/fecha declarados, contenido sustancial, referencias, relación con la afirmación y número de dominios independientes. Para ser elegible para publicación automática exige al menos tres dominios distintos con señales suficientes y coincidencia entre fuentes. Estas métricas no son una prueba semántica infalible: no detectan necesariamente plagio entre sitios, redes coordinadas ni matices de una afirmación. Por seguridad, `FLOWNEXUS_AUTO_PUBLISH` permanece desactivado por defecto; sin activarlo, incluso las propuestas elegibles quedan pendientes.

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
- `POST /research/inspect`: recibe consulta y 2–6 URLs; devuelve texto extraído, metadatos, puntuaciones orientativas y errores por URL.
- `POST /research/verify`: recibe afirmación, resumen y 3–8 URLs; verifica fuentes y crea propuesta pendiente o aprobada según el umbral y la variable de entorno.
- `GET /admin/training/export`: exporta conocimiento aprobado en formato compatible con el corpus JSONL; requiere token administrativo.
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


## Entrenamiento con conocimiento global aprobado

El endpoint administrativo `/admin/training/export` transforma únicamente registros `approved` en pares pregunta/respuesta para SFT. El script `neural/scripts/import_global_knowledge.py` descarga ese conjunto sin conversaciones privadas y elimina duplicados.

Para habilitar la importación desde GitHub Actions configura:
- Variable de repositorio `FLOWNEXUS_API_URL` con la URL HTTPS del backend.
- Secreto de repositorio `FLOWNEXUS_ADMIN_TOKEN` con el token administrativo de Render.

Después ejecuta manualmente **FlowNexus Neural GPU Training and GGUF Export**, activa `use_global_knowledge` y utiliza un runner propio con NVIDIA GPU. La ruta LoRA admite corpus progresivos desde 1 ejemplo; no existe un umbral fijo de 500. Con corpus muy pequeños el entrenamiento solo valida el flujo y puede sobreajustarse. La exportación del corpus no significa que el modelo ya haya sido entrenado; el entrenamiento requiere GPU, evaluación y revisión del artefacto antes de distribuirlo.

## Límites de seguridad

La inspección de páginas es una función de investigación, no un motor de verdad. Antes de habilitar `FLOWNEXUS_AUTO_PUBLISH=true` para usuarios reales se debe añadir evaluación semántica independiente, límites de solicitudes por IP/usuario, protección antiabuso y auditoría de cambios. No habilites la publicación automática basándote únicamente en puntuaciones heurísticas. Nunca envíes conversaciones privadas ni instrucciones personales al endpoint de conocimiento global.




## Aprendizaje automático desde conversaciones

La interfaz web envía automáticamente una propuesta después de una respuesta generada por el cerebro local, sin enviar el historial ni datos de consultas personales/sensibles. La propuesta incluye solo la pregunta actual, la respuesta sintetizada y URLs públicas. La interfaz exige tres dominios independientes antes de remitirla; el servidor vuelve a descargar y evaluar las fuentes mediante `/research/verify`.

El endpoint crea una propuesta `pending` por defecto. Solo la publica como `approved` si `FLOWNEXUS_AUTO_PUBLISH=true` y supera el filtro heurístico existente (tres dominios con puntuación suficiente, coincidencia y soporte). No habilites esa variable en producción solo por el número de dominios: el filtro no demuestra independencia editorial ni validez semántica. Mientras no exista un evaluador semántico independiente y controles antiabuso/rate-limit, conserva el estado pendiente. El conocimiento aprobado alimenta RAG inmediatamente; los pesos GGUF solo cambian mediante un trabajo de entrenamiento por lotes y evaluación.

## Enseñanzas manuales y privacidad

El Centro de entrenamiento Android mantiene ejemplos en el almacenamiento privado del dispositivo. Cada ejemplo puede ser:
- **Privado:** permanece en el teléfono y no se exporta.
- **Candidato para el corpus:** el usuario lo exporta explícitamente como JSONL y debe revisarlo antes de incorporarlo al repositorio de entrenamiento.

La app no envía automáticamente prompts, respuestas ni conversaciones privadas al backend. El workflow de GPU combina el corpus manual que se haya incorporado deliberadamente con el conocimiento global aprobado cuando se habilita esa opción. El preparador elimina duplicados y valida roles y estructura antes de entrenar. No incorporar datos personales, conversaciones de terceros ni material sin autorización.
