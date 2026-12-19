# FlowNexus Neural — Beta de modelo

Estado: **infraestructura inicial; todavía no existe un modelo FlowNexus entrenado ni un APK beta con pesos integrados**.

## Objetivo

Crear una variante especializada de FlowNexus para un grupo pequeño de pruebas. La primera iteración usa como punto de partida `Qwen/Qwen3-0.6B` (Apache-2.0, sujeto a conservar los avisos de licencia) y adapta su comportamiento mediante LoRA/QLoRA. El modelo base no es propiedad de FlowNexus; la identidad de FlowNexus se construirá mediante datos propios, evaluación, adaptadores, herramientas y versiones posteriores.

Modelo base: https://huggingface.co/Qwen/Qwen3-0.6B

## Fases

1. **Datos:** reunir ejemplos originales, autorizados y revisados. No usar conversaciones privadas ni datos personales.
2. **Validación:** ejecutar `python scripts/validate_dataset.py data/train.jsonl`.
3. **Entrenamiento:** preparar un entorno con GPU siguiendo `requirements.txt` y ejecutar `python scripts/train_lora.py --dataset data/train.jsonl --output outputs/flownexus-neural-beta`.
4. **Evaluación:** ejecutar el mismo conjunto en base y adaptado con `python neural/scripts/evaluate_model.py --output reports/base.json` y `python neural/scripts/evaluate_model.py --adapter outputs/flownexus-neural-beta/adapter-final --output reports/beta.json`. Revisar manualmente respuestas y pruebas de código; el porcentaje de coincidencias es solo una señal básica.
5. **Exportación:** fusionar el adaptador con el modelo base mediante `scripts/merge_adapter.py`, convertir a GGUF con llama.cpp fijado en el workflow y cuantizar Q4_K_M. Registrar hashes, versiones y licencias.
6. **Android beta:** publicar el GGUF validado como asset de un GitHub Release con el nombre `flownexus-neural-q4_k_m.gguf`; ejecutar el workflow Android con `model_release_tag` para empaquetarlo en el APK. Sin esa etiqueta, el APK conserva la importación manual.

## Esquema de datos

Un JSONL por ejemplo. Cada línea debe ser un objeto con `messages`, una lista de mensajes `{role, content}`. Roles admitidos: `user` y `assistant`; cada ejemplo debe terminar en `assistant`. No incluyas datos personales, historiales reales, secretos, contenido con derechos sin permiso ni instrucciones maliciosas.

## Recursos y límites

El script exige al menos 500 ejemplos válidos para permitir un experimento inicial; ese mínimo no significa que el modelo esté listo para usuarios. Para una beta pública pequeña, el objetivo inicial es reunir al menos 2.000 ejemplos diversos, revisados y sin duplicados, más un conjunto de evaluación independiente que no se use para entrenar. La calidad y cobertura importan más que inflar el número con paráfrasis repetidas. El entrenamiento requiere un entorno de GPU compatible y puede consumir bastante memoria y almacenamiento. El teléfono Android será el dispositivo de inferencia, no el entorno de entrenamiento. La beta inicial no promete que un modelo de 0.6B supere a modelos grandes: se medirá con pruebas reproducibles.

## Privacidad de beta

- No recopilar conversaciones automáticamente.
- Los informes de fallos deben excluir mensajes y datos identificativos por defecto.
- La participación debe ser voluntaria y limitada a testers autorizados.
- No publicar adaptadores o corpus hasta revisar licencia, privacidad y calidad.
- Los conocimientos compartidos se guardan en la API global solo después de revisión; no se incorporan automáticamente a los pesos del modelo.

## Criterio de salida

No etiquetar una compilación como beta funcional hasta tener: modelo GGUF versionado, licencia y procedencia documentadas, pruebas de carga Android, batería de evaluación completada, mediciones de RAM/latencia y un mecanismo de rollback.


## Dirección estratégica: aprendizaje conectado, investigación y entrenamiento desde cero
La arquitectura objetivo se documenta en [LEARNING_ARCHITECTURE.md](LEARNING_ARCHITECTURE.md). FlowNexus será principalmente online: investigará en Internet, contrastará fuentes y sincronizará una biblioteca global para que el conocimiento validado esté disponible a todos los usuarios. La biblioteca personal permanecerá aislada. La app no necesita ser completamente offline; la caché local será una capacidad complementaria para continuidad limitada.

El baseline LoRA existente sirve únicamente para experimentación y comparación; no representa un modelo fundacional propio. El objetivo a largo plazo incluye un modelo pequeño inicializado aleatoriamente y entrenado con corpus licenciado, trazable y evaluado. La investigación y la actualización de la biblioteca pueden ocurrir continuamente, pero no deben confundirse con la actualización de pesos. Los conocimientos globales requieren validación, control de licencias y privacidad antes de compartirse o entrar en un corpus de entrenamiento. Las conversaciones privadas no se incorporan automáticamente.
