# FlowNexus AI Web

Interfaz PWA alojada en GitHub Pages y cargada desde el contenedor Android.

## Estado

- La aplicación Android aloja esta interfaz en WebView.
- `FlowNexusNative` conecta la página con el motor Flutter/llama.cpp local.
- El envío de mensajes utiliza streaming de tokens desde el modelo GGUF integrado.
- La investigación existente y la persistencia comprimida siguen ejecutándose en Android.
- El historial se entrega únicamente al WebView local para reconstruir la conversación; no se envía al backend.
- En un navegador normal, sin el puente nativo, el chat permanece deshabilitado.
- La interfaz Flutter anterior se conserva como respaldo seleccionable en `mobile/lib/main.dart`.

## Contrato actual

`FlowNexusNative.postMessage(JSON)` recibe:
- `{type:"capabilities", id}` para consultar versión del puente, estado del modelo y capacidades.
- `{type:"send", id, text, stream:true}` para enviar exclusivamente el mensaje nuevo.

La app responde mediante `window.FlowNexusUI.onNativeEvent(event)` con:
- `capabilities` / `ready` / `runtime`
- `token` para cada fragmento generado.
- `complete` al finalizar.
- `error` ante errores.

El contrato no anuncia cancelación todavía; no debe mostrarse como capacidad disponible hasta implementarla y probarla.

## Publicación

El workflow `.github/workflows/deploy-pages.yml` publica el contenido de `web/` cuando los cambios llegan a `beta/neural-foundation`. En Settings → Pages, la fuente debe ser **GitHub Actions**.

URL esperada: https://darvispolanco.github.io/FlowNexus-IA/

## Actualizaciones

Incrementar `CACHE_VERSION` en `sw.js` cuando cambie el conjunto de recursos. La nueva versión se precarga antes de activarse; los recursos antiguos se eliminan al activar la nueva caché.