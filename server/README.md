# FlowNexus Global Knowledge API

Servicio central para conocimiento general compartido entre instalaciones de FlowNexus. La API **no recibe ni almacena conversaciones, historiales, nombres, identificadores de usuario ni archivos privados**.

## Arquitectura de datos

- `global_knowledge`: afirmaciones, resúmenes, categoría, idioma, fuentes y estado editorial.
- `pending`: propuesta privada para revisión; no aparece en búsquedas públicas.
- `approved`: conocimiento revisado, visible para todos los clientes.
- `rejected`: propuesta descartada.
- Huella SHA-256 de la afirmación normalizada para bloquear duplicados exactos.

El MVP requiere aprobación administrativa antes de publicar. No existe aprendizaje automático autónomo ni publicación automática de resultados web. Esto evita convertir páginas manipuladas, spam o datos personales en conocimiento compartido.

## Ejecutar localmente

```bash
cd server
python -m venv .venv
# Activar el entorno virtual y después:
pip install -r requirements.txt
export FLOWNEXUS_ADMIN_TOKEN="$(python -c 'import secrets; print(secrets.token_urlsafe(48))')"
uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Comprobar `GET /health`. En desarrollo, la documentación está en `/docs`.

## Base de datos

Por defecto usa SQLite local para desarrollo. Para un servicio compartido en producción, configura PostgreSQL mediante `DATABASE_URL`, por ejemplo:

`postgresql+psycopg://usuario:clave@host:5432/flownexus`

Configura `FLOWNEXUS_ADMIN_TOKEN` como secreto de entorno del proveedor. No lo guardes en Git ni dentro del APK. El endpoint de escritura exige Bearer token y no debe exponerse a clientes móviles.

## API

- `GET /knowledge?q=consulta&language=es&limit=10`: solo devuelve elementos aprobados.
- `POST /knowledge/candidates`: registra una propuesta pendiente; requiere token administrativo.
- `GET /admin/candidates`: lista propuestas pendientes; requiere token.
- `POST /admin/candidates/{id}/approve`: aprueba una propuesta; requiere token.
- `POST /admin/candidates/{id}/reject`: rechaza una propuesta; requiere token.

Las propuestas exigen afirmación, resumen y al menos una URL HTTP(S). Las URL son referencias, no prueba automática de veracidad: el revisor debe abrirlas y contrastar su contenido antes de aprobar.

## Despliegue real

Construye la imagen con `docker build -t flownexus-knowledge server` y despliega el contenedor en un servicio HTTPS con volumen persistente o PostgreSQL administrado. Establece `DATABASE_URL`, `FLOWNEXUS_ENV=production` y `FLOWNEXUS_ADMIN_TOKEN` en el panel de secretos. El repositorio por sí solo no aloja ni activa el servicio.

## Pruebas

Desde `server/`: `pip install -r requirements.txt pytest httpx` y `pytest -q`.
