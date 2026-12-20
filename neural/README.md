# FlowNexus Neural — aprendizaje progresivo

## Estado

Infraestructura experimental. No se ha entrenado ni publicado todavía un modelo FlowNexus propio. La app dispone de un Centro de entrenamiento que guarda ejemplos localmente en el teléfono.

## Cómo crece el conocimiento

1. En la app abre **Centro de entrenamiento** y pulsa **Enseñar**.
2. Escribe el prompt/pregunta y la respuesta esperada.
3. **Solo mi dispositivo** conserva el ejemplo privado en el teléfono y nunca lo exporta.
4. **Candidato para el corpus** marca un ejemplo escrito por el usuario para exportarlo manualmente. La exportación no lo publica ni lo entrena por sí sola.
5. Exporta los candidatos como JSONL desde el Centro de entrenamiento y revisa el archivo antes de incorporarlo a `neural/data/train.jsonl` en una rama privada/autorizada.
6. El workflow GPU une el corpus manual con el conocimiento global aprobado (si se activa), elimina duplicados y valida los ejemplos antes del entrenamiento.

No se envían chats ni ejemplos privados al backend. La exportación de candidatos es una acción manual y explícita. No incorpores datos personales, mensajes de terceros ni material sin autorización.

## Preparar corpus local

```bash
python neural/scripts/prepare_corpus.py \
  --output neural/data/prepared-training.jsonl \
  neural/data/train.jsonl neural/data/global-approved.jsonl
python neural/scripts/validate_dataset.py neural/data/prepared-training.jsonl
```

El preparador normaliza espacios, comprueba roles user/assistant, elimina duplicados y escribe un archivo temporal verificado antes de sustituir el resultado. Ante un ejemplo inválido falla sin sobrescribir un corpus anterior válido.

## Entrenamiento progresivo

La ruta LoRA permite desde 1 ejemplo, sin umbral fijo de 500. Con un ejemplo no existe evaluación separada; con dos o más se reserva una fracción para evaluación. Los conjuntos pequeños solo sirven para validar el proceso y pueden producir sobreajuste. Se debe ampliar gradualmente el corpus y mantener una evaluación independiente representativa.

La ejecución requiere un runner propio con NVIDIA CUDA. El teléfono ejecuta inferencia, no entrenamiento LoRA.

## Licencia y privacidad

La base inicial experimental es Qwen3-0.6B. Revisar y conservar su licencia y avisos antes de redistribuir pesos o adaptadores. Los ejemplos deben ser originales o tener permiso/licencia. Nunca usar conversaciones privadas para entrenamiento global.
