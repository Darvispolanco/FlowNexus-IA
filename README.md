# FlowNexus AI

Agente modular de inteligencia artificial con cerebro local, memoria privada,
investigación verificable y herramientas de ejecución.

## Dirección del proyecto

FlowNexus está migrando de un cliente que dependía de una API comercial a una
arquitectura de inferencia local mediante modelos GGUF y llama.cpp.

### Principios

- Local primero: las conversaciones se procesan en el dispositivo.
- Sin claves API ni créditos por mensaje para la inferencia local.
- Memoria aislada por conversación.
- Archivos de conversación comprimidos sin pérdida.
- Adaptación de recursos según la memoria disponible.
- Búsqueda web automática en DuckDuckGo y Wikipedia; Crossref para consultas académicas.\n- Solo se envía el mensaje actual a los buscadores, no el historial privado.
- Aprendizaje controlado: los datos privados no se convierten en información compartida.
- Ninguna función se declara terminada sin pruebas.

## Aplicación Android

Consulta el archivo mobile/README.md para cargar un modelo local y compilar el APK.
El modelo GGUF se instala por separado para que cada dispositivo pueda elegir uno
acorde a su capacidad y espacio disponible.

## Motor Python

src/ contiene el agente experimental para escritorio. Su migración completa al motor
local y al nuevo esquema de memoria continúa en desarrollo.

## Estado

Desarrollo activo por fases. La app Android ya incorpora inferencia GGUF local,
memoria gzip por conversación, exportación TXT y búsqueda bibliográfica Crossref
con referencias APA 7 básicas y aviso de metadatos faltantes. Siguen pendientes la
investigación web general integrada en el chat, compresión/archivo multimedia, el
aprendizaje controlado y las pruebas en dispositivos físicos.
