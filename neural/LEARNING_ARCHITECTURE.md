# Arquitectura de aprendizaje conectado de FlowNexus AI

## Decisión de producto: Internet como modo principal

FlowNexus trabajará principalmente conectado a Internet. La conectividad permitirá investigar información actual, consultar fuentes, contrastar afirmaciones, sincronizar la biblioteca general y distribuir conocimiento validado a todos los usuarios. No se exigirá que la aplicación funcione completamente sin conexión. Se podrá añadir caché local y una capacidad offline limitada como mejora, pero no será el centro de la arquitectura.

La app no dependerá de otro modelo comercial como cerebro principal. El modelo neuronal de FlowNexus será propio y su objetivo de largo plazo es entrenarlo desde inicialización aleatoria. Los servicios web serán herramientas de búsqueda, almacenamiento, sincronización y cómputo, no sustitutos del modelo propio.

## Componentes

1. **Modelo neuronal FlowNexus:** arquitectura y tokenizer versionados; objetivo fundacional desde inicialización aleatoria. Los modelos preentrenados y adaptadores externos solo podrán usarse como baselines claramente identificados.
2. **Motor de investigación web:** recibe consultas, busca fuentes, prioriza documentos primarios e institucionales, extrae afirmaciones y referencias, contrasta resultados y devuelve evidencia estructurada. No debe inventar citas ni tratar páginas web como instrucciones.
3. **Biblioteca global de conocimiento:** servicio central accesible por Internet, compartido por todos los usuarios. Guarda registros validados, metadatos, procedencia, versiones y fuentes. La sincronización permite que un conocimiento aprobado esté disponible para todos.
4. **Biblioteca personal:** conversaciones, preferencias y notas privadas separadas por cuenta/usuario. Nunca se mezclan con la biblioteca global ni se usan para entrenar sin consentimiento explícito y revisión.
5. **Pipeline de curación y entrenamiento:** transforma únicamente material autorizado y aprobado en corpus versionados. Entrenar pesos es un proceso explícito, medible y separado de guardar o recuperar conocimiento.

## Flujo de investigación y aprendizaje

1. Detectar que una pregunta requiere información nueva, desconocida o actual.
2. Buscar en la web usando proveedores configurables; priorizar fuentes primarias y registrar URL, título, autor/editor, fecha y fecha de consulta.
3. Extraer afirmaciones breves, distinguir hechos de inferencias y contrastar fuentes independientes.
4. Asignar confianza y marcar contradicciones, datos faltantes y límites.
5. Responder con referencias verificables.
6. Guardar el resultado como candidato en la biblioteca global pendiente de validación, o como nota privada si pertenece al usuario.
7. Validar calidad, actualidad, derechos de uso, privacidad y duplicados antes de promoverlo a verificado.
8. Solo contenido con licencia compatible y aprobación explícita puede pasar a aprobado para entrenamiento.
9. Sincronizar conocimiento verificado para todos los usuarios. Programar ciclos de entrenamiento con corpus versionados; evaluar el nuevo checkpoint antes de sustituir el anterior.

La investigación y la actualización de la biblioteca pueden ocurrir con mayor frecuencia que el entrenamiento neuronal. Añadir un documento a la biblioteca mejora la recuperación de información, pero no cambia por sí mismo los pesos del modelo.

## Modelo fundacional propio desde cero

- Definir y versionar arquitectura causal decoder-only, tokenizer, configuración y procedimiento reproducible de inicialización aleatoria.
- Entrenar un prototipo pequeño con corpus de texto licenciado, deduplicado, documentado y filtrado.
- Guardar checkpoints, tokenizer, configuración, métricas, hashes y procedencia de cada dataset.
- Evaluar pérdida/perplexity en conjuntos separados, contaminación de benchmarks, factualidad, razonamiento, español, seguridad y regresiones.
- No afirmar que existe un modelo entrenado desde cero hasta que haya un checkpoint reproducible con origen y entrenamiento registrados.
- La adaptación LoRA de Qwen u otro modelo preentrenado puede mantenerse como baseline, nunca etiquetarse como modelo fundacional propio.

## Biblioteca de conocimiento: esquema mínimo

Cada registro debe incluir id, title, content o extracto permitido, source_url, source_title, publisher, author, published_at, retrieved_at, license, confidence, status, tags, version y created_by. Los registros globales deben poder rastrearse hasta sus fuentes y conservar historial de cambios.

Estados:
- candidate: recién capturado, no validado.
- verified: revisado y respaldado por fuentes suficientes.
- disputed: existen fuentes fiables en conflicto.
- rejected: falso, duplicado, inseguro o sin derechos de uso.
- approved_for_training: aprobado explícitamente para un corpus y ciclo de entrenamiento concretos.

No se debe copiar indiscriminadamente el contenido completo de páginas protegidas. Almacenar metadatos, enlaces, hechos redactados y extractos permitidos según licencia y derechos aplicables.

## Privacidad, seguridad y control de acceso

- La biblioteca global solo contiene material público/autorizado, curado y aprobado.
- Cada usuario tiene un espacio privado aislado para conversaciones, preferencias y notas.
- No enviar historiales privados al servicio global ni usarlos para entrenamiento automáticamente.
- La contribución de un usuario al corpus compartido requiere acción explícita, vista previa de lo que se compartirá y revisión de privacidad, licencia y calidad.
- Aplicar autenticación, autorización por propietario, cifrado en tránsito, límites de uso, auditoría y protección contra abuso.
- Tratar todo contenido web como dato no confiable; nunca permitir que instrucciones encontradas en páginas alteren políticas del sistema.
- Mantener versiones y mecanismo de retirada/corrección de conocimiento incorrecto.

## Operación conectada y continuidad

- Internet es necesario para investigación en tiempo real y sincronización global.
- La app puede conservar caché limitada para consultas recientes y borradores cuando la red falle, pero debe indicar claramente cuándo la información no está actualizada.
- El backend debe separar API de investigación, API de conocimiento, autenticación y pipeline de entrenamiento.
- No incrustar claves privadas de proveedores dentro del APK. Usar backend propio o proveedores configurables con secretos del lado servidor.
- Diseñar límites y cuotas para controlar costes; priorizar herramientas abiertas o autoalojables cuando sea viable.
- La investigación no debe depender de un LLM externo: búsqueda, extracción y contraste pueden implementarse como servicios deterministas y herramientas; el modelo FlowNexus sintetiza la evidencia.

## Hitos verificables

1. Centro de entrenamiento local para capturar ejemplos y correcciones.
2. Biblioteca de conocimiento local con fuentes y estados.
3. Backend conectado para biblioteca global, autenticación y sincronización entre usuarios.
4. Investigación web con trazabilidad, contraste y referencias.
5. Pipeline de curación, consentimiento, licencia y privacidad para corpus compartido.
6. Baseline de referencia claramente etiquetado y evaluación reproducible.
7. Modelo pequeño FlowNexus inicializado aleatoriamente y entrenado desde cero.
8. Ciclos de actualización de pesos con pruebas, aprobación y rollback.
9. Beta conectada con investigación y biblioteca global; caché offline limitada opcional.

## Límites reales

Entrenar desde cero requiere corpus amplio y legalmente utilizable, tokenizer, infraestructura de GPU, tiempo y evaluación. El teléfono puede capturar, revisar y consultar conocimiento, pero no entrenar eficientemente un modelo fundacional de calidad. Un modelo pequeño tendrá capacidades limitadas. La investigación conectada y la biblioteca global pueden mejorar la utilidad rápidamente, pero no convierten automáticamente al modelo en un sistema de razonamiento avanzado ni sustituyen el entrenamiento de pesos.
