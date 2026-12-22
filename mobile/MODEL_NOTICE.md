# FlowNexus AI — modelo neuronal inicial

La compilación Android integra automáticamente el archivo GGUF **SmolLM2-135M-Instruct Q4_K_M** como cerebro inicial local.

- Modelo original: HuggingFaceTB/SmolLM2-135M-Instruct.
- Conversión GGUF: Unsloth, repositorio `unsloth/SmolLM2-135M-Instruct-GGUF`.
- Revisión fijada: `9e6855bc4be717fca1ef21360a1db4b29d5c559a`.
- Archivo: `SmolLM2-135M-Instruct-Q4_K_M.gguf`.
- SHA-256: `ed5fa30c487b282ec156c29062f1222e5c20875a944ac98289dbd242e947f747`.
- Tamaño publicado: 105,454,144 bytes.
- Licencia declarada por el repositorio del modelo: Apache-2.0.
- Fuente: https://huggingface.co/unsloth/SmolLM2-135M-Instruct-GGUF

## Alcance y evolución

Este es un modelo base pequeño de terceros, no un modelo creado desde cero por FlowNexus. Su función es permitir que la app tenga inferencia local desde la primera instalación. Por su tamaño, su capacidad y su dominio del español son limitados; no debe presentarse como un asistente avanzado.

Las enseñanzas del usuario se almacenan como conocimiento recuperable y permanecen separadas de la memoria global. No modifican automáticamente los pesos. Los ejemplos aprobados y no privados podrán incorporarse a corpus de entrenamiento, evaluarse y utilizarse para preparar versiones propias posteriores. Cada versión nueva debe superar pruebas antes de reemplazar el modelo instalado.

La compilación puede sustituir este modelo inicial por un GGUF propio publicado en una GitHub Release, indicando `model_release_tag` al ejecutar manualmente el workflow. El archivo se valida antes de empaquetarlo.

Las conversaciones privadas nunca se envían automáticamente al corpus global ni al entrenamiento.
