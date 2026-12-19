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

## Requisitos

- Android 8.0 (API 26) o superior.
- Un modelo GGUF compatible.
- Espacio libre suficiente para el modelo y la memoria de inferencia.

## Compilar

GitHub Actions genera el APK de lanzamiento al abrir un pull request o modificar
mobile en main. El artefacto se publica como FlowNexus-Android-APK.

## Alcance de esta fase

Incluye el motor de inferencia local, carga de modelos GGUF, conversaciones separadas,
almacenamiento gzip y exportación TXT. Investigación web integrada, APA 7, aprendizaje
controlado y archivo multimedia comprimido se desarrollarán en fases siguientes.


Validación automatizada: el flujo de CI ejecuta formato, análisis estático, pruebas unitarias y compilación APK.
