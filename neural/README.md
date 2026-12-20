# FlowNexus Neural — Beta de modelo

Estado: **infraestructura inicial; todavía no existe un modelo FlowNexus entrenado ni un APK beta con pesos integrados**.

## Objetivo

Crear una variante especializada de FlowNexus para pruebas. La ruta LoRA usa como punto de partida `Qwen/Qwen3-0.6B` (Apache-2.0, sujeto a conservar los avisos de licencia). El modelo base no es propiedad de FlowNexus; la identidad de FlowNexus se construirá mediante datos propios, evaluación, adaptadores, herramientas y versiones posteriores.

Modelo base: https://huggingface.co/Qwen/Qwen3-0.6B

## Fases

1. **Datos:** reunir ejemplos originales, autorizados y revisados. No usar conversaciones privadas ni datos personales.
2. **Validación:** ejecutar `python scripts/validate_dataset.py data/train.jsonl`.
3. **Entrenamiento progresivo:** preparar un entorno con GPU siguiendo `requirements.txt` y ejecutar `python scripts/train_lora.py --dataset data/train.jsonl --output outputs/flownexus-neural-beta`. El mínimo técnico predeterminado es **1 ejemplo**; no existe una barrera fija de 500.
4. **Evaluación:** ejecutar `python neural/scripts/evaluate_model.py --output reports/base.json` y la misma orden con `--adapter outputs/flownexus-neural-beta/adapter-final`. Revisar manualmente respuestas y pruebas; las coincidencias de palabras son solo una señal básica.
5. **Exportación:** fusionar el adaptador con el modelo base mediante `scripts/merge_adapter.py`, convertir a GGUF con llama.cpp fijado en el workflow y cuantizar Q4_K_M. Registrar hashes, versiones y licencias.
6. **Android beta:** publicar el GGUF validado como asset de un GitHub Release con el nombre `flownexus-neural-q4_k_m.gguf`; ejecutar el workflow Android con `model_release_tag`. Sin esa etiqueta, el APK conserva la importación manual.

## Aprendizaje incremental y límites

El corpus puede comenzar con un solo ejemplo y crecer conforme se incorporen nuevos ejemplos revisados. Con 1 ejemplo, el entrenamiento usa todos los datos para entrenar y omite la evaluación separada; con 2 o más, reserva una parte para evaluación. Los conjuntos diminutos sirven para comprobar el flujo técnico, no para producir un asistente competente: pueden causar memorización y sobreajuste. A medida que el corpus crezca, se debe mantener un conjunto de evaluación independiente y representativo, no reutilizarlo como entrenamiento.

No se debe confundir guardar una enseñanza con modificar inmediatamente los pesos neuronales. Las enseñanzas se almacenan primero en el corpus o la biblioteca de conocimiento; una ejecución de entrenamiento posterior genera una nueva versión del adaptador. El entrenamiento requiere GPU CUDA compatible y puede consumir bastante memoria y almacenamiento. El teléfono Android será el dispositivo de inferencia, no el entorno de entrenamiento.

El modelo base inicial de 0.6B no garantiza superar modelos grandes. Se medirán calidad, cobertura, latencia y consumo con pruebas reproducibles. La ruta de entrenamiento desde cero es independiente de LoRA y seguirá desarrollándose gradualmente.

## Privacidad de beta

- No recopilar conversaciones automáticamente.
- Los informes de fallos deben excluir mensajes y datos identificativos por defecto.
- La participación debe ser voluntaria y limitada a testers autorizados.
- No publicar adaptadores o corpus hasta revisar licencia, privacidad y calidad.
- Los conocimientos compartidos se guardan en la API global solo después de revisión; no se incorporan automáticamente a los pesos del modelo.

## Criterio de salida

No etiquetar una compilación como beta funcional hasta tener: modelo GGUF versionado, licencia y procedencia documentadas, pruebas de carga Android, batería de evaluación completada, mediciones de RAM/latencia y un mecanismo de rollback.
