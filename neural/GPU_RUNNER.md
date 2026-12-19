# Ejecución de entrenamiento en GPU

El workflow `.github/workflows/neural-gpu-training.yml` requiere un runner propio etiquetado `self-hosted, linux, x64, gpu`. No se ejecuta en los runners estándar de GitHub y no se debe configurar un equipo personal como runner de un repositorio público sin revisar los riesgos de seguridad.

## Requisitos del runner

- Linux x86_64, Python 3.11+, Git, CMake y compilador C/C++.
- GPU NVIDIA compatible, driver CUDA funcional y memoria suficiente para el modelo base, secuencias y optimizador.
- Espacio libre para checkpoints, modelo fusionado y GGUF intermedio/final.
- Runner de GitHub Actions instalado y registrado con las etiquetas exactas anteriores.
- Acceso de red a Hugging Face y GitHub Releases.

## Preparar corpus

Colocar el archivo revisado en `neural/data/train.jsonl`. No subir conversaciones privadas ni material sin licencia. Ejecutar:

```bash
python neural/scripts/validate_dataset.py neural/data/train.jsonl
wc -l neural/data/train.jsonl
```

Se requieren al menos 500 filas únicas válidas para el experimento inicial. La meta de beta es 2.000+ ejemplos revisados. No reducir el umbral para hacer que el workflow pase.

## Ejecutar

En GitHub: Actions → FlowNexus Neural GPU Training and GGUF Export → Run workflow. Mantener `dataset_path=neural/data/train.jsonl`. El workflow entrena, evalúa base y adaptado, fusiona LoRA, convierte y cuantiza GGUF, y sube los reportes y el modelo como artifact.

## Empaquetar Android

Descargar el artifact, revisar manualmente los informes y los casos de evaluación. Solo después de aprobarlo, crear un GitHub Release y adjuntar el archivo con nombre exacto `flownexus-neural-q4_k_m.gguf`. Luego ejecutar Build FlowNexus Android APK indicando la etiqueta del Release en `model_release_tag`. La aplicación copia el modelo empaquetado al almacenamiento privado y lo carga automáticamente al iniciar.

El workflow Android sin etiqueta construye un APK sin pesos incluidos. No confundirlo con una beta autónoma.

## Condiciones para declarar beta

No distribuir hasta completar revisión humana ciega, pruebas de código, privacidad, resistencia a prompt injection, memoria máxima, latencia, compatibilidad con los dispositivos objetivo y rollback. Un resultado de pérdida de validación o un porcentaje heurístico aislado no demuestra calidad suficiente.
