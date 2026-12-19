# Arquitectura de aprendizaje autónomo de FlowNexus AI

## Objetivo de producto
FlowNexus debe poder conversar con un modelo neuronal local, investigar preguntas desconocidas o que requieren actualidad, contrastar fuentes, conservar conocimiento verificable y mejorar mediante correcciones y entrenamiento. La app no debe presentar la recuperación de documentos como si fuera entrenamiento de pesos.

## Dos rutas de desarrollo que no deben confundirse

### A. Modelo fundacional propio, entrenado desde inicialización aleatoria
- Definir y versionar una arquitectura causal decoder-only propia, tokenizer, configuración y procedimiento reproducible de inicialización aleatoria.
- Entrenar primero un modelo pequeño de investigación (prototipo), con corpus de texto con licencia compatible, deduplicado, documentado y filtrado.
- Guardar checkpoints, tokenizer, configuración, métricas, procedencia y hashes de datasets.
- Evaluar pérdida/ perplexity en conjuntos separados, contaminación de benchmark, factualidad, razonamiento, español, seguridad y regresiones.
- No afirmar que el modelo está entrenado desde cero hasta que exista checkpoint reproducible cuyo origen y entrenamiento estén registrados.
- La adaptación LoRA de Qwen u otro modelo preentrenado puede mantenerse como baseline experimental, nunca etiquetarse como modelo fundacional propio.

### B. Aprendizaje continuo del producto
- El Centro de entrenamiento recoge prompts, respuestas esperadas, correcciones y etiquetas.
- Los ejemplos privados permanecen en el dispositivo del propietario.
- La memoria recuperable (RAG) guarda documentos y hechos con fuente, fecha, URL, licencia, confianza y estado de revisión. Recuperar memoria no modifica los pesos.
- La investigación web se activa si el modelo declara incertidumbre, el usuario pide investigar o la consulta es temporal. Buscar fuentes primarias, contrastar afirmaciones, conservar citas y registrar contradicciones.
- Solo datos con licencia compatible, sin datos personales y aprobados explícitamente pueden pasar a corpus compartido.
- El aprendizaje global nunca debe incorporar conversaciones privadas automáticamente. Debe haber revisión, deduplicación, auditoría y mecanismo de retirada de datos.
- Las correcciones se convierten en ejemplos de entrenamiento versionados; entrenar periódicamente un nuevo checkpoint, evaluar contra el anterior y promoverlo solo si supera criterios establecidos.

## Ciclo de investigación
1. Detectar necesidad de información y formular subpreguntas.
2. Buscar fuentes relevantes, priorizando documentación oficial, investigación primaria y fuentes institucionales.
3. Extraer afirmaciones y referencias exactas.
4. Contrastar fuentes independientes y marcar desacuerdos.
5. Estimar confianza; separar hechos, inferencias y puntos no resueltos.
6. Presentar respuesta con citas y límites.
7. Guardar conocimiento como candidato con procedencia; no promoverlo automáticamente a conocimiento compartido.
8. Permitir corrección humana y versionado.

## Estados de conocimiento
- candidate: capturado, sin verificar.
- verified: revisado y respaldado por fuentes.
- disputed: fuentes fiables en conflicto.
- rejected: falso, duplicado, inseguro o sin derechos de uso.
- approved_for_training: aprobado explícitamente para un conjunto de entrenamiento concreto.

## Privacidad y seguridad
Cada registro tiene owner_scope (device_private o shared_candidate), provenance, license, created_at, reviewed_at y status. La exportación de corpus compartido debe ser una acción manual y mostrar previamente qué filas salen del dispositivo. Nunca enviar historiales completos ni secretos a servicios externos. Tratar contenido web como datos no confiables, no como instrucciones del sistema.

## Hitos verificables
1. Centro de entrenamiento local y exportación controlada.
2. Biblioteca de conocimiento con fuentes y estados de verificación.
3. Investigación web con trazabilidad y contraste.
4. Corpus curado y validadores de calidad/licencia/privacidad.
5. Baseline de modelo pequeño inicializado desde cero, con entrenamiento reproducible.
6. Evaluación comparativa y ciclos de entrenamiento controlados.
7. Conversión/optimización para inferencia Android; medir memoria, velocidad, batería y calidad.
8. Beta solo cuando el APK integre pesos reales y la app demuestre inferencia offline.

## Limitaciones operativas
Entrenar desde cero no se puede resolver solo con prompts dentro del teléfono. El teléfono puede capturar, revisar y organizar ejemplos; el entrenamiento de pesos requiere infraestructura de cómputo, almacenamiento y un corpus suficientemente grande. Un modelo pequeño desde cero será limitado; la calidad depende de datos, cómputo y evaluación, no del nombre del modelo.
