# FlowNexus AI para Android

Esta versión inicia la migración a un cerebro GGUF ejecutado mediante llama.cpp.
El modelo realiza la inferencia; los servicios conectados amplían la investigación y
la memoria compartida. FlowNexus no necesita depender de una API comercial de modelos.

## Activar el cerebro neuronal

1. Consigue un modelo GGUF compatible con llama.cpp cuya licencia permita tu uso.
2. Abre FlowNexus y pulsa Cargar modelo.
3. Selecciona el archivo GGUF. La aplicación lo copia a su almacenamiento privado.
4. Espera a que el modelo se cargue y comienza a conversar.

El modelo no se incluye en el APK actual. La meta es integrar un modelo propio cuando
exista un checkpoint entrenado y evaluado. No se debe presentar un APK sin pesos como
una versión con el cerebro neuronal integrado.

## Memoria privada

Cada conversación se almacena separadamente y se comprime con gzip sin pérdida.
Se pueden recuperar, eliminar y exportar conversaciones. El contexto enviado al modelo
contiene exclusivamente la conversación abierta. La app no transmite el historial
privado a los buscadores ni a la biblioteca global.

## Investigación conectada

Cada mensaje activa investigación web automática. La app consulta DuckDuckGo y
Wikipedia; en consultas académicas también consulta Crossref para recuperar metadatos
bibliográficos. Los resultados se entregan al modelo como contexto temporal.

El servicio central FlowNexus añade el endpoint \`GET /research/search\`. Si se configura
\`FLOWNEXUS_RESEARCH_API\`, las búsquedas pasan por el backend de FlowNexus; si no, la app
usa DuckDuckGo directamente. Solo se envía el texto de la consulta actual, nunca el
historial privado. Cuando la API está configurada, la app envía hasta tres URLs HTTPS al
endpoint `POST /research/inspect`, que descarga y extrae el texto de las páginas HTML
públicas. El modelo local recibe ese contenido junto con métricas heurísticas de
relevancia y señales de calidad para contrastar coincidencias y discrepancias. Las
puntuaciones no garantizan veracidad y no sustituyen el juicio sobre el contenido.

## Biblioteca global

La aplicación puede consultar conocimiento aprobado por el equipo de FlowNexus.
La consulta envía únicamente el texto de la pregunta y el idioma. Solo los registros
aprobados son visibles para todos los usuarios. Las propuestas pendientes o rechazadas
no aparecen en búsquedas públicas. La recepción y aprobación de propuestas requieren
el token administrativo del servidor; ese secreto nunca debe incluirse en el APK.

## Backend conectado

El backend ya está desplegado en Render con HTTPS:

- API: https://flownexus-api-hssu.onrender.com
- Estado: https://flownexus-api-hssu.onrender.com/health
- Investigación web: `GET /research/search` y `POST /research/inspect`
- Conocimiento global aprobado: `GET /knowledge`

El workflow de Android configura automáticamente estas variables al compilar:

- `FLOWNEXUS_KNOWLEDGE_API=https://flownexus-api-hssu.onrender.com`
- `FLOWNEXUS_RESEARCH_API=https://flownexus-api-hssu.onrender.com`

Para una compilación manual:

```bash
flutter build apk --release \
  --dart-define=FLOWNEXUS_KNOWLEDGE_API=https://flownexus-api-hssu.onrender.com \
  --dart-define=FLOWNEXUS_RESEARCH_API=https://flownexus-api-hssu.onrender.com
```

La base PostgreSQL actual es del plan gratuito y tiene vencimiento previsto para el
19 de enero de 2027. No debe tratarse como almacenamiento permanente; antes de ese
límite habrá que migrar a una base persistente o renovar el servicio según las opciones
disponibles. El token administrativo permanece únicamente en Render y nunca debe
incluirse en el APK.

## Requisitos

- Android 8.0 (API 26) o superior.
- Un modelo GGUF compatible con la compilación actual.
- Conexión a Internet para investigación y sincronización.
- Espacio libre suficiente para el modelo y la memoria de inferencia.


La verificación y registro de propuestas está disponible en el backend mediante
`POST /research/verify`. La publicación automática permanece desactivada por defecto
hasta incorporar una verificación semántica robusta y controles antiabuso. La
exportación de conocimientos aprobados para entrenamiento se realiza mediante el
endpoint administrativo, nunca con historiales privados de usuarios.

## Compilación de verificación

La respuesta alternativa muestra evidencia web si falla la inferencia local. La compilación Android incluye este cambio; requiere prueba en dispositivo.
