const connection=document.querySelector('#connection');
const runtime=document.querySelector('#runtime');
const conversation=document.querySelector('#conversation');
const composer=document.querySelector('#composer');
const prompt=document.querySelector('#prompt');
const send=composer.querySelector('button');
const pending=new Map();
let sequence=0;
let busy=false;
let capabilities=null;
const researchApi='https://flownexus-api-hssu.onrender.com';
let webOnly=false;

function nativeRequest(type,payload={},handlers={}) {
  if(!window.FlowNexusNative?.postMessage) return Promise.reject(new Error('El motor local solo está disponible dentro de la aplicación Android.'));
  const id=String(++sequence);
  return new Promise((resolve,reject)=>{
    const timeout=setTimeout(()=>{
      pending.delete(id);
      reject(new Error('FlowNexus tardó demasiado en responder. La solicitud se liberó para que puedas reintentar.'));
    },180000);
    pending.set(id,{resolve,reject,onToken:handlers.onToken,onStatus:handlers.onStatus,timeout});
    try{window.FlowNexusNative.postMessage(JSON.stringify({type,id,...payload}));}
    catch(error){clearTimeout(timeout);pending.delete(id);reject(error);}
  });
}
window.FlowNexusBridge={
  getCapabilities:()=>nativeRequest('capabilities'),
  getModelStatus:()=>nativeRequest('capabilities'),
  sendMessage:(text,handlers={})=>nativeRequest('send',{text,stream:true},handlers)
};

window.FlowNexusUI={
  onNativeEvent(event){
    if(!event||typeof event!=='object') return;
    if(event.type==='conversationReset'){
      conversation.replaceChildren();
      showWelcome();
      conversation.dataset.hydrated='yes';
      capabilities=event;
      connection.textContent=event.localInference===true?'Cerebro neuronal local activo':'Preparando cerebro local';
      runtime.textContent=event.localInference===true?'En línea':'Preparando';
      send.disabled=busy;
      prompt.value='';
      prompt.style.height='auto';
      prompt.focus();
      return;
    }
    if(event.type==='ready'||event.type==='runtime'||event.type==='capabilities'){
      capabilities=event;
      const available=event.localInference===true;
      connection.textContent=available?'Cerebro neuronal local activo':'Preparando cerebro local';
      runtime.textContent=available?'En línea':'Preparando';
      send.disabled=busy;
      prompt.placeholder='Escribe a FlowNexus…';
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
    if(event.type==='progress'&&item){item.onStatus?.(event.message||'Pensando…');return;}
    if(event.type==='token'&&item){
      item.onToken?.(event.token||'');
      return;
    }
    if(event.type==='complete'&&item){
      clearTimeout(item.timeout);
      item.resolve(event.snapshot||event);
      pending.delete(String(event.id));
      busy=false;
      send.disabled=busy;
      return;
    }
    if(event.type==='error'&&item){
      clearTimeout(item.timeout);
      item.reject(new Error(event.message||'Error del motor local.'));
      pending.delete(String(event.id));
      busy=false;
      send.disabled=!capabilities?.localInference;
    }
  }
};

function showWelcome(){
  const welcome=document.createElement('div');
  welcome.className='welcome';
  welcome.id='welcome';
  const orb=document.createElement('div');
  orb.className='orb';
  orb.textContent='✳';
  const heading=document.createElement('h1');
  heading.textContent='Piensa. Investiga. Construye.';
  const description=document.createElement('p');
  description.textContent='Escribe tu pregunta para conversar con FlowNexus. El modelo neuronal se ejecuta en tu dispositivo.';
  welcome.append(orb,heading,description);
  conversation.appendChild(welcome);
}
function appendStreamedToken(current,token){
  if(current.classList.contains('thinking')){current.textContent='';current.classList.remove('thinking');}
  current.textContent+=token;
  conversation.scrollTop=conversation.scrollHeight;
  if(current.textContent.length<900) return current;
  const text=current.textContent;
  const floor=Math.max(0,text.length-260);
  let split=-1;
  for(const marker of ['\n','. ','? ','! ','; ']){
    const found=text.lastIndexOf(marker);
    if(found>floor) split=Math.max(split,found+1);
  }
  if(split<1) return current;
  const remainder=text.slice(split).trimStart();
  current.textContent=text.slice(0,split).trimEnd();
  return addBubble('assistant',remainder);
}
function setThinking(output,message='Pensando…'){
  output.classList.add('thinking','pending');
  output.classList.remove('error');
  output.textContent=message;
  conversation.scrollTop=conversation.scrollHeight;
}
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
    webOnly=true;
    connection.textContent='Investigación web disponible';
    runtime.textContent='Modo web';
    send.disabled=false;
    prompt.placeholder='Escribe a FlowNexus…';
    return;
  }
  try{await nativeRequest('capabilities');}
  catch(error){
    connection.textContent='No se pudo conectar con el cerebro local';
    runtime.textContent='Sin conexión';
    addBubble('assistant',error.message,'error');
  }
}
// Respuestas locales deterministas para saludos: no requieren inferencia ni búsqueda.
function conversationalReply(text){
  const q=text.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/[¿?¡!.,;:]/g,' ').replace(/\s+/g,' ').trim();
  if(/^(hola|buenas|buenos dias|buenas tardes|buenas noches)( (hola|buenas|buenos dias|buenas tardes|buenas noches))?$/.test(q)) return '¡Hola! ¿En qué puedo ayudarte?';
  if(/^(si )?(hola )?(como estas|que tal|como te va)( (como estas|que tal|como te va))?$/.test(q)) return 'Estoy listo para ayudarte. ¿Qué necesitas?';
  if(/^(gracias|muchas gracias|ok|de acuerdo)$/.test(q)) return 'De nada. ¿En qué más puedo ayudarte?';
  return null;
}
composer.addEventListener('submit',async event=>{
  event.preventDefault();
  const text=prompt.value.trim();
  if(!text||busy)return;
  prompt.value='';
  prompt.style.height='auto';
  document.querySelector('#welcome')?.remove();
  addBubble('user',text);
  let output=addBubble('assistant','Pensando…', 'pending thinking');
  let fullAnswer='';
  busy=true;send.disabled=true;
  try{
    const quick=conversationalReply(text);
    if(quick!==null){
      output.textContent=quick;
    }else if(webOnly||!capabilities?.localInference){
      output.textContent=await researchAnswer(text,message=>setThinking(output,message));
    }else {
      setThinking(output,'Pensando… buscando información y preparando una respuesta.');
      await window.FlowNexusBridge.sendMessage(text,{onStatus:message=>setThinking(output,message),onToken:token=>{
        fullAnswer+=token;
        output=appendStreamedToken(output,token);
      }});
      // Solo se propone conocimiento general; nunca se transmite el historial privado.
      void learnFromConversation(text,fullAnswer).catch(()=>{});
    }
    output.classList.remove('pending','thinking');
  }catch(error){
    output.classList.remove('pending','thinking');output.classList.add('error');
    try{output.textContent=await researchAnswer(text,message=>setThinking(output,message));output.classList.remove('error','thinking');}
    catch{showRetry(output,text);}
  }finally{
    busy=false;send.disabled=false;prompt.focus();
  }
});
prompt.addEventListener('input',()=>{
  prompt.style.height='auto';
  prompt.style.height=Math.min(prompt.scrollHeight,160)+'px';
});
if('serviceWorker'in navigator&&location.protocol.startsWith('http')){
  window.addEventListener('load',()=>navigator.serviceWorker.register('./sw.js').catch(console.error));
}
initialize();

// Public research fallback. Only the current question is sent, never chat history.
async function researchAnswer(question,onStatus=()=>{}){
  const q=question.trim();
  if(q.length<2) return 'Escribe una pregunta más específica para investigar.';
  onStatus('Pensando… buscando fuentes relevantes.');
  const response=await fetch(researchApi+'/research/search?'+new URLSearchParams({q,limit:'5'}),{signal:AbortSignal.timeout(45000)});
  if(!response.ok) throw new Error('Búsqueda no disponible');
  const results=await response.json();
  onStatus('Pensando… leyendo y comparando los resultados.');
  if(!Array.isArray(results)||!results.length) return 'No encontré fuentes para esta consulta. Prueba con una pregunta más específica.';
  let sources=[];
  const urls=results.map(r=>r.url).filter(u=>typeof u==='string'&&u.startsWith('https://')).slice(0,5);
  if(urls.length>=2){
    onStatus('Pensando… consultando el contenido de las fuentes.');
    try{
      const inspected=await fetch(researchApi+'/research/inspect',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({query:q,source_urls:urls}),signal:AbortSignal.timeout(60000)});
      if(inspected.ok){const data=await inspected.json();sources=Array.isArray(data.sources)?data.sources:[];}
    }catch{}
  }
  const evidence=sources.length?sources:results;
  // Extrae pasajes relacionados con la pregunta; no presenta resultados como hechos verificados.
  const words=value=>String(value).toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').match(/[a-z0-9]{3,}/g)||[];
  const stop=new Set(['que','cual','como','quien','quienes','donde','cuando','para','por','del','las','los','una','uno','con','son','the','what','how','sobre','explica','dime']);
  const terms=[...new Set(words(q).filter(w=>!stop.has(w)))];
  const score=value=>{const tokens=new Set(words(value));return terms.reduce((n,w)=>n+(tokens.has(w)?1:0),0);};
  const seen=new Set();
  const ranked=evidence.filter(r=>r&&typeof r.url==='string'&&/^https?:\/\//i.test(r.url)&&!/(^|\.)wikipedia\.org$/i.test(new URL(r.url).hostname)).map(r=>{
    const content=String(r.content||r.snippet||'').replace(/\s+/g,' ').trim();
    const passages=content.split(/(?<=[.!?])\s+/).filter(p=>p.length>=30&&p.length<=700);
    const best=passages.map(p=>({p,n:score(p)})).sort((a,b)=>b.n-a.n)[0];
    return {r,passage:best?.p||content.slice(0,400),rank:score(r.title||'')*2+(best?.n||0)};
  }).filter(x=>x.rank>0).sort((a,b)=>b.rank-a.rank);
  const selected=[];
  for(const item of ranked){
    const host=new URL(item.r.url).hostname.replace(/^www\./,'');
    if(seen.has(host)||!item.passage)continue;
    seen.add(host);selected.push(item);
    if(selected.length===3)break;
  }
  if(!selected.length)return 'No encontré evidencia suficientemente relacionada con la pregunta. Prueba a formularla de manera más específica.';
  onStatus('Pensando… organizando la información encontrada.');
  return 'Información localizada en fuentes web (extractos relevantes, no una respuesta verificada):\n\n'+selected.map(({r,passage},i)=>(i+1)+'. '+r.title+'\n'+passage+'\n'+r.url).join('\n\n');
}

// Registra conocimiento factual surgido de una conversación, sin transmitir el historial.
// Las consultas personales o sensibles nunca se proponen para la memoria compartida.
function isShareableKnowledgeQuestion(question,answer){
  const privatePattern=/\b(mi|mis|yo|me|mío|mía|tengo|siento|estoy|soy|salud|diagnóstico|medicamento|contraseña|password|dirección|teléfono|cuenta bancaria|tarjeta|familia|amigo|pareja|dónde vivo|where do i live|my health|my password)\b/i;
  if(privatePattern.test(question)||privatePattern.test(answer)) return false;
  return question.trim().length>=20 && answer.trim().length>=40;
}

async function learnFromConversation(question,answer){
  if(!isShareableKnowledgeQuestion(question,answer)) return;
  // El backend recibe únicamente una consulta general, la respuesta sintetizada y URLs públicas.
  const searchResponse=await fetch(researchApi+'/research/search?'+new URLSearchParams({q:question.trim().slice(0,300),limit:'6'}),{signal:AbortSignal.timeout(30000)});
  if(!searchResponse.ok) return;
  const results=await searchResponse.json();
  if(!Array.isArray(results)) return;
  const urls=[...new Set(results.map(item=>item?.url).filter(url=>typeof url==='string'&&url.startsWith('https://'))) ].slice(0,6);
  if(urls.length<3) return;
  const inspectResponse=await fetch(researchApi+'/research/inspect',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({query:question.trim().slice(0,300),source_urls:urls}),signal:AbortSignal.timeout(60000)});
  if(!inspectResponse.ok) return;
  const inspected=await inspectResponse.json();
  const sources=Array.isArray(inspected.sources)?inspected.sources:[];
  const independent=[...new Set(sources.map(source=>source.domain).filter(Boolean))];
  if(independent.length<3) return;
  const verifiedUrls=sources.map(source=>source.url).filter(url=>typeof url==='string'&&url.startsWith('https://'));
  if(verifiedUrls.length<3) return;
  await fetch(researchApi+'/research/verify',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({claim:question.trim().slice(0,3000),summary:answer.trim().slice(0,8000),category:'general',language:'es',source_urls:verifiedUrls.slice(0,8)}),signal:AbortSignal.timeout(60000)});
}

function showRetry(output,question){
  output.classList.remove('pending');
  output.classList.add('error');
  output.textContent='No se pudo completar la respuesta. Comprueba la conexión.';
  const button=document.createElement('button');
  button.type='button';
  button.textContent='Reintentar';
  button.style.cssText='display:block;margin-top:10px;padding:8px 14px;border:1px solid currentColor;border-radius:10px;background:transparent;color:inherit;cursor:pointer';
  output.appendChild(button);
  button.addEventListener('click',async()=>{
    if(busy)return;
    busy=true;send.disabled=true;button.disabled=true;
    output.classList.remove('error');output.classList.add('pending');output.textContent='Reintentando…';
    try{
      if(!webOnly&&capabilities?.localInference){
        let answer='';
        let retryOutput=output;
        setThinking(output,'Pensando… retomando la generación.');
        await window.FlowNexusBridge.sendMessage(question,{onStatus:message=>setThinking(output,message),onToken:t=>{answer+=t;retryOutput=appendStreamedToken(retryOutput,t);}});
        if(!answer.trim())throw new Error('Respuesta vacía');
      }else{
        output.textContent=await researchAnswer(question);
      }
      output.classList.remove('pending','thinking');
    }catch{
      try{output.textContent=await researchAnswer(question);output.classList.remove('pending');}
      catch{showRetry(output,question);}
    }finally{busy=false;send.disabled=false;conversation.scrollTop=conversation.scrollHeight;}
  });
}
