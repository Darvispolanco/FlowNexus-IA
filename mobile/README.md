# FlowNexus AI para Android

Esta versión inicia la migración a un cerebro local GGUF ejecutado mediante llama.cpp.
La inferencia se realiza en el teléfono: no se configura una API comercial ni se consumen
créditos por mensaje.

## Activar el cerebro local

1. Consigue un modelo GGUF compatible con llama.cpp cuya licencia permita tu uso.
2. Abre FlowNexus y pulsa el icono de memoria o el botón Cargar modelo.
3. Selecciona el archivo GGUF. La aplicación lo copia a su almacenamiento privado.
4. Espera a que el modelo se cargue y comienza a conversar.

El modelo no se incluye en el APK para evitar que la instalación sea enorme y permitir
seleccionar un tamaño apropiado para cada dispositivo. La memoria disponible determina
parámetros conservadores de contexto y aceleración. Antes de importarlo se valida la
cabecera GGUF; la copia se verifica antes de sustituir un modelo previo y se selecciona
el modelo válido más reciente al reiniciar.

## Memoria comprimida y privada

Cada conversación se almacena en su propio archivo JSON comprimido con gzip sin pérdida.
El índice también se comprime. Se pueden recuperar, eliminar y exportar conversaciones
individualmente. El contexto enviado al modelo contiene exclusivamente la conversación
abierta; no se mezclan historiales. La pregunta se guarda antes de iniciar la inferencia
y también se conserva la respuesta parcial si ocurre un error. Si el índice se daña o
falta, la aplicación intenta reconstruirlo a partir de los archivos gzip recuperables,
sin borrar los archivos que no pueda leer.

La compresión gzip no altera la calidad de imágenes ni vídeos. La gestión de archivos
multimedia comprimidos y su extracción bajo demanda se implementará en una fase posterior.

## Investigación web automática

Cada mensaje del usuario activa una búsqueda web automática; no es necesario escribir
«investiga» ni pulsar un botón. La app consulta el buscador web DuckDuckGo y Wikipedia.
En consultas científicas o bibliográficas también consulta Crossref para recuperar
metadatos de publicaciones y referencias APA 7. Los resultados se entregan al modelo
GGUF como contexto temporal para que los analice y redacte la respuesta.

Solo se envía el texto del mensaje actual a los servicios de búsqueda; el historial
privado de la conversación no se transmite. El buscador devuelve títulos, enlaces y
fragmentos, no garantiza acceso ni lectura del contenido completo de cada página.
FlowNexus debe contrastar resultados, priorizar fuentes primarias, indicar incertidumbre
y no inventar citas. Wikipedia es una fuente enciclopédica y Crossref aporta metadatos,
no texto completo ni validación de conclusiones. La investigación requiere Internet;
si la conexión falla, la app informa que no pudo obtener fuentes y el modelo responde
con sus conocimientos, señalando sus límites.

El modelo GGUF continúa siendo el motor de razonamiento. La investigación web no lo
sustituye: amplía su contexto con información externa reciente. La calidad final depende
también de la capacidad del modelo elegido y de la disponibilidad/calidad de las fuentes.

## Requisitos

- Android 8.0 (API 26) o superior.
- Un modelo GGUF compatible.
- Espacio libre suficiente para el modelo y la memoria de inferencia.

## Compilar

GitHub Actions genera el APK de lanzamiento al abrir un pull request o modificar
mobile en main. El artefacto se publica como FlowNexus-Android-APK.

## Alcance de esta fase

Incluye el motor de inferencia local, carga de modelos GGUF, conversaciones separadas,
almacenamiento gzip, exportación TXT, búsqueda web bajo demanda en Wikipedia y consulta
de metadatos académicos en Crossref con referencias APA 7 básicas. La investigación web
general más amplia, la verificación profunda de fuentes, el aprendizaje controlado y el
archivo multimedia comprimido se desarrollarán en fases siguientes.


## Memoria global compartida (servidor opcional)

La app puede consultar conocimiento general aprobado por el equipo de FlowNexus. La
consulta envía únicamente el texto de la pregunta actual y el idioma; nunca envía el
historial, los nombres, los archivos ni los mensajes anteriores. Solo recibe registros
que el servidor haya marcado como aprobados. Las propuestas pendientes o rechazadas no
son visibles para los clientes.

Para conectar una instancia ya desplegada, compila con:

```bash
flutter build apk --release --dart-define=FLOWNEXUS_KNOWLEDGE_API=https://TU-DOMINIO
```

No se ha configurado un dominio porque el backend aún necesita despliegue HTTPS y una
base de datos PostgreSQL persistente. No introduzcas el token administrativo en el APK:
ese secreto solo debe existir en el entorno del servidor.
