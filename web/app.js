const connection = document.querySelector('#connection');
const notice = document.querySelector('#runtimeNotice');
const composer = document.querySelector('#composer');
const prompt = document.querySelector('#prompt');
const send = composer.querySelector('button');
const bridge = window.FlowNexusBridge;

async function initialize() {
  if (bridge && typeof bridge.getCapabilities === 'function') {
    try {
      const capabilities = await bridge.getCapabilities();
      if (capabilities?.localInference === true && typeof bridge.sendMessage === 'function') {
        connection.textContent = 'Puente Android detectado';
        notice.querySelector('strong').textContent = 'Motor neuronal local disponible';
        notice.querySelector('p').textContent = 'La conexión nativa está detectada. La conversación se habilitará cuando el adaptador de streaming compatible esté activo.';
        // Do not enable chat until the versioned streaming adapter is implemented and verified.
        return;
      }
    } catch (error) {
      console.error('No se pudo consultar FlowNexusBridge', error);
    }
  }
  connection.textContent = 'Vista web · motor local no disponible';
}
composer.addEventListener('submit', event => {
  event.preventDefault();
  // Deliberately disabled until the native bridge exists: never fake an AI response
  // and never send private chat content to the shared-knowledge API.
});
if ('serviceWorker' in navigator && location.protocol.startsWith('http')) {
  window.addEventListener('load', () => navigator.serviceWorker.register('./sw.js').catch(console.error));
}
initialize();