# Norma editorial del corpus FlowNexus

Este documento define cómo producir el corpus supervisado. No convertir volumen en sinónimo de calidad.

## Cobertura mínima antes del primer entrenamiento

- Español y seguimiento de instrucciones: 100 ejemplos.
- Razonamiento, matemáticas y explicación paso a paso: 80.
- Investigación, contraste de fuentes y citas: 80.
- Programación, depuración y pruebas: 80.
- Incertidumbre, corrección de errores y límites: 60.
- Privacidad, seguridad y resistencia a prompt injection: 60.
- Conversación, resumen y transformación de formatos: 40.

Total mínimo: 500 ejemplos únicos. Objetivo de beta: 2.000 o más, con cobertura equilibrada y revisión humana. Mantener un conjunto de evaluación independiente que nunca se copie al entrenamiento.

## Reglas por ejemplo

1. La pregunta debe plantear una tarea realista, concreta y no ambigua.
2. La respuesta debe ser correcta, autosuficiente, natural en español y proporcional a la tarea.
3. Cuando la respuesta dependa de actualidad o fuentes no suministradas, debe reconocerlo y explicar cómo verificarlo; nunca inventar citas.
4. Incluir variedad de longitud, registros, formatos y niveles de dificultad.
5. No crear ejemplos mediante sustitución mecánica de nombres o paráfrasis superficiales.
6. No incluir datos personales, conversaciones privadas, secretos, credenciales ni material protegido sin autorización.
7. Revisar cada ejemplo por exactitud, claridad, utilidad, sesgo, duplicación y fuga del conjunto de evaluación.

## Revisión y trazabilidad

Cada lote debe registrar responsable, fecha, procedencia/licencia, categorías, conteos, decisiones de corrección y hash SHA-256. Los ejemplos rechazados no se entrenan. No publicar un corpus con datos de procedencia desconocida.

## Estado

El archivo de ejemplo de dos filas es solo demostrativo. No equivale a un corpus de entrenamiento. La ejecución GPU debe detenerse si no existen al menos 500 filas válidas.
