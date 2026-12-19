# FlowNexus AI para Android

Aplicación Flutter para Android. Esta primera versión integra chat con OpenAI
Responses API, almacenamiento local del historial y configuración segura de
la API key en el dispositivo.

## Generar APK

El workflow de GitHub Actions genera el APK de lanzamiento al modificar
`mobile/**` en `main`, o manualmente desde Actions.

El archivo se publica como artefacto `FlowNexus-Android-APK`. Los artefactos
de Actions son temporales; para distribución pública estable se debe crear
una GitHub Release y adjuntar el APK.

## Configuración

Abre FlowNexus, pulsa el icono de ajustes y configura tu propia API key y
un modelo disponible en tu cuenta de API. El uso de la API puede generar
cargos independientes de la suscripción de ChatGPT.

La clave no se guarda en el repositorio ni se incrusta en el APK.
