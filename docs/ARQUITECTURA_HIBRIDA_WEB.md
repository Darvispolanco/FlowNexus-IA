# Arquitectura híbrida de FlowNexus IA

## Decisión

FlowNexus IA evolucionará a una arquitectura híbrida: interfaz web/PWA servida desde un origen HTTPS y motor neuronal nativo integrado en Android. La interfaz podrá actualizarse al publicar una nueva versión web, sin reconstruir ni descargar la APK para cada cambio de presentación o lógica web.

Esta migración no elimina el cliente Android ni sustituye el modelo GGUF por un servicio externo.

## Componentes

1. **Interfaz web/PWA**: conversación, navegación, historial visual, centro de entrenamiento, configuración y pantallas nuevas. Se distribuye desde un origen HTTPS controlado por FlowNexus. Debe incluir manifiesto, service worker, caché versionada y estrategia de actualización que no deje una sesión usando recursos mezclados.
2. **Contenedor Android**: mantiene el paquete, permisos y almacenamiento privado. Aloja la interfaz web y expone un puente JavaScript de capacidades explícitas.
3. **Motor neuronal local**: conserva llama.cpp y el GGUF dentro de la APK. El puente permite enviar mensajes al motor local y recibir tokens progresivamente; el modelo no se descarga del servidor.
4. **Backend**: mantiene investigación web, inspección de fuentes y RAG global. Las conversaciones e historiales siguen siendo locales y privados.

## Contrato del puente nativo

La interfaz web no debe depender directamente de APIs Android. Debe usar una capa FlowNexusBridge con capacidades versionadas:

- getCapabilities() y getAppInfo().
- sendMessage(messages, options) con streaming de tokens y cancelación.
- getModelStatus() y acciones de carga/importación solo cuando estén disponibles.
- Operaciones locales explícitas para historial y exportación.
- Errores tipados y límites de tamaño.

En navegador normal, sin contenedor Android, la PWA debe mostrar claramente que el motor neuronal local no está disponible. No debe enviar conversaciones al backend como alternativa silenciosa.

## Actualizaciones

- Cambios de interfaz y funciones web: despliegue web, actualización automática de PWA y control de versión de assets.
- Cambios del motor JNI, dependencias nativas, permisos Android o GGUF integrado: nueva APK.
- El service worker debe activar una versión completa de assets en conjunto, conservar el borrador de entrada y evitar borrar datos locales.
- La interfaz debe detectar incompatibilidad entre versión web y versión mínima del puente Android y mostrar una explicación, no fallar silenciosamente.

## Privacidad y conocimiento

- No transmitir historial, mensajes anteriores, archivos privados ni ejemplos personales al backend.
- La investigación envía únicamente la consulta actual y las URLs necesarias.
- El RAG compartido expone solo conocimiento aprobado.
- La investigación, la memoria global y el corpus de entrenamiento son componentes distintos. Una búsqueda web no modifica los pesos del modelo.
- No activar publicación automática basada únicamente en puntuaciones heurísticas.

## Migración por etapas

### Etapa 1 — Base web independiente
Crear la PWA responsive, manifiesto, service worker, sistema de versiones y contrato TypeScript del puente. Añadir pruebas de actualización y privacidad. No eliminar la interfaz Flutter existente.

### Etapa 2 — Contenedor Android
Añadir WebView y el puente nativo al proyecto Flutter/Android. Mantener el GGUF embebido y validar que se carga desde almacenamiento privado. Implementar streaming, cancelación y gestión de errores.

### Etapa 3 — Migración funcional
Migrar conversación, historial, exportación, investigación, centro de entrenamiento y ajustes, validando cada capacidad contra la implementación Android actual. Mantener un fallback nativo hasta completar pruebas.

### Etapa 4 — Despliegue y operación
Publicar la PWA en un hosting HTTPS con despliegue automático tras CI. Añadir comprobación de compatibilidad, rollback de assets y monitorización. No desplegar producción desde cada commit de feature: solo desde la rama de producción o una aprobación explícita.

### Etapa 5 — Retirada controlada de UI antigua
Retirar pantallas Flutter únicamente después de pruebas en dispositivos físicos, verificación de persistencia, funcionamiento sin conexión del shell y recuperación ante una versión web incompatible.

## Criterios de aceptación

- Un cambio de UI llega a una instalación existente sin descargar otra APK.
- El GGUF permanece dentro de la APK y la inferencia sigue ejecutándose localmente.
- La app no envía conversaciones al backend.
- Historial y ajustes sobreviven a una actualización web y a un reinicio.
- La PWA no muestra una falsa disponibilidad del motor local en navegador.
- Las actualizaciones de APK siguen reservadas para cambios nativos o del modelo.
- CI ejecuta pruebas web, Android y de contrato antes del despliegue.
