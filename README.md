# FlowNexus AI

Agente de inteligencia artificial conectado a Internet, con razonamiento GGUF,
memoria privada, investigación web automática y herramientas de ejecución.

## Dirección del proyecto

FlowNexus combina un modelo GGUF propio como motor de razonamiento con investigación
web automática. Cada mensaje activa búsquedas externas sin que el usuario tenga que
pedirlas; la conexión amplía el conocimiento y permite consultar información reciente.

### Principios

- Cerebro GGUF propio: razonamiento mediante un modelo seleccionado por el usuario.
- Conectividad web: investigación automática para cada consulta.
- Sin claves API comerciales ni cobros por mensaje del motor GGUF.
- Memoria aislada por conversación.
- Archivos de conversación comprimidos sin pérdida.
- Adaptación de recursos según la memoria disponible.
- Búsqueda web automática en DuckDuckGo y Wikipedia; Crossref para consultas académicas.
- Solo se envía el mensaje actual a los buscadores, no el historial privado.
- Aprendizaje controlado: los datos privados no se convierten en información compartida.
- Ninguna función se declara terminada sin pruebas.

## Aplicación Android

Consulta mobile/README.md para instalar el modelo GGUF y compilar el APK. El modelo se
instala por separado. La investigación web requiere conexión a Internet.

## Motor Python

src/ contiene el agente experimental para escritorio. Su migración completa al motor
local y al nuevo esquema de memoria continúa en desarrollo.

## Estado

Desarrollo activo por fases. La app Android incorpora inferencia GGUF local, memoria
gzip por conversación, exportación TXT e investigación web automática por mensaje.
La búsqueda general usa DuckDuckGo y Wikipedia; Crossref se consulta para preguntas
académicas. Siguen pendientes la lectura y extracción profunda de páginas y textos
completos, compresión multimedia, aprendizaje controlado y pruebas en dispositivos físicos.


## Memoria global compartida

El servicio central está en `server/`. Su API permite que todas las instalaciones consulten
conocimiento general aprobado, sin compartir conversaciones ni historiales privados.
Las propuestas se mantienen pendientes hasta que un administrador contraste sus fuentes
y las apruebe. La API usa SQLite en desarrollo y PostgreSQL cuando se configura
`DATABASE_URL` en el despliegue. Consulta `server/README.md`.

El servidor ya está implementado en el repositorio, pero **todavía no está desplegado en
un dominio público**. La aplicación Android solo consulta la memoria global cuando se
compila con `--dart-define=FLOWNEXUS_KNOWLEDGE_API=https://TU-DOMINIO`. Sin esa variable,
la app continúa funcionando con la investigación web existente y no intenta conectarse
a un servidor inexistente.
