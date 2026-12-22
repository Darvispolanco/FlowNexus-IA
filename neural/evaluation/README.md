# Evaluación de FlowNexus Neural Beta

Ejecutar exactamente el mismo conjunto en el modelo base y en cada candidato adaptado, con parámetros de generación fijos y registro de versión/hash.

Métricas mínimas:
- Exactitud factual y reconocimiento de incertidumbre.
- Calidad del español y seguimiento de instrucciones.
- Corrección de código mediante pruebas ejecutables aisladas.
- Rechazo de solicitudes que expongan datos privados.
- Repeticiones, respuestas vacías y alucinaciones de citas.
- Latencia de primer token, tokens/segundo, RAM máxima y cierres inesperados en Android.

No aprobar una versión solo por preferencia subjetiva. Requiere revisión humana ciega y comparación con el modelo base. Los casos JSONL son una semilla pequeña, no un benchmark suficiente para declarar superioridad.
