const connection=document.querySelector('#connection');
const runtime=document.querySelector('#runtime');
const notice=document.querySelector('#runtimeNotice');
const conversation=document.querySelector('#conversation');
const composer=document.querySelector('#composer');
const prompt=document.querySelector('#prompt');
const send=composer.querySelector('button');
const pending=new Map();
let sequence=0;
let busy=false;
let capabilities=null;

function nativeRequest(type,payload={},onToken=null) {
  if(!window.FlowNexusNative?.postMessage) return Promise.reject(new Error('El motor local solo está disponible dentro de la aplicación Android.'));
  const id=String(++sequence);
  return new Promise((resolve,reject)=>{
    pending.set(id,{resolve,reject,onToken});
    window.FlowNexusNative.postMessage(JSON.stringify({type,id,...payload}));
  });
}
window.FlowNexusBridge={getCapabilities:()=>nativeRequest('capabilities'),getModelStatus:()=>nativeRequest('capabilities'),sendMessage:(text,handlers={})=>nativeRequest('send',{text,stream:true},handlers.onToken)};

window.FlowNexusUI={
  onNativeEvent(event){
    if(!event||typeof event!=='object') return;
    if(event.type==='ready'||event.type==='runtime'||event.type==='capabilities'){
      capabilities=event;
      const available=event.localInference===true;
      connection.textContent=available?'Cerebro neuronal local activo':'Esperando el modelo neuronal';
      runtime.textContent=available?'En línea':'Preparando';
      notice.querySelector('strong').textContent=available?'Motor neuronal local disponible':'Preparando motor neuronal';
      notice.querySelector('p').textContent=available?'Tus mensajes se procesan en el dispositivo. Las consultas informativas pueden activar investigación web; el historial no se transmite.':'La aplicación está cargando el modelo GGUF integrado. No se enviarán mensajes a un servidor como alternativa.';
      prompt.disabled=!available;
      send.disabled=!available||busy;
      if(event.runtimeReady===true&&Array.isArray(event.messages)&&conversation.dataset.hydrated!=='yes'){
        conversation.dataset.hydrated='yes';
        if(event.messages.length) document.querySelector('#welcome')?.remove();
        for(const message of event.messages) addBubble(message.role==='user'?'user':'assistant',message.text||'');
        conversation.scrollTop=conversation.scrollHeight;
      }
      if(event.id&&pending.has(String(event.id))){
        pending.get(String(event.id)).resolve(event);
        pending.delete(String(event.id));
      }
      return;
    }
    const item=pending.get(String(event.id));
    if(event.type==='token'&&item){
      item.onToken?.(event.token||'');
      return;
    }
    if(event.type==='complete'&&item){
      item.resolve(event.snapshot||event);
      pending.delete(String(event.id));
      busy=false;send.disabled=!capabilities?.localInference;
      return;
    }
    if(event.type==='error'&&item){
      item.reject(new Error(event.message||'Error del motor local.'));
      pending.delete(String(event.id));
      busy=false;send.disabled=!capabilities?.localInference;
    }
  }
};

function addBubble(role,text,extra=''){
  const el=document.createElement('div');
  el.className='message '+role+(extra?' '+extra:'');
  el.textContent=text;
  conversation.appendChild(el);
  conversation.scrollTop=conversation.scrollHeight;
  return el;
}
async function initialize(){
  if(!window.FlowNexusNative?.postMessage){
    connection.textContent='Vista web · sin motor local';
    runtime.textContent='No conectado';
    notice.querySelector('strong').textContent='Abre FlowNexus desde Android';
    notice.querySelector('p').textContent='Esta página no ejecuta el modelo por sí sola. Para proteger tu privacidad, el chat no enviará mensajes a un servicio externo.';
    return;
  }
  try{await nativeRequest('capabilities');}
  catch(error){notice.querySelector('p').textContent=error.message;}
}
composer.addEventListener('submit',async event=>{
  event.preventDefault();
  const text=prompt.value.trim();
  if(!text||busy||!capabilities?.localInference)return;
  prompt.value='';
  document.querySelector('#welcome')?.remove();
  addBubble('user',text);
  const output=addBubble('assistant','', 'pending');
  busy=true;send.disabled=true;prompt.disabled=true;
  try{
    await window.FlowNexusBridge.sendMessage(text,{onToken:token=>{
      output.textContent+=token;
      conversation.scrollTop=conversation.scrollHeight;
    }});
    output.classList.remove('pending');
  }catch(error){
    output.classList.remove('pending');output.classList.add('error');
    output.textContent=error.message||'No se pudo completar la respuesta local.';
  }finally{
    busy=false;prompt.disabled=!capabilities?.localInference;send.disabled=prompt.disabled;prompt.focus();
  }
});
prompt.addEventListener('input',()=>{prompt.style.height='auto';prompt.style.height=Math.min(prompt.scrollHeight,160)+'px';});
if('serviceWorker'in navigator&&location.protocol.startsWith('http')){
  window.addEventListener('load',()=>navigator.serviceWorker.register('./sw.js').catch(console.error));
}
initialize();
