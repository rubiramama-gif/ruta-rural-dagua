# Ruta Rural Dagua

Aplicación web progresiva para conectar pasajeros rurales con conductores en Dagua, Valle del Cauca.

## Requisitos

- Proyecto de Supabase con autenticación por correo y contraseña.
- Tablas `profiles` y `trip_requests`.
- GitHub Pages habilitado mediante Actions.

## Configuración de Supabase

Ejecuta `supabase/schema.sql` en el editor SQL de Supabase.

Después confirma que Authentication permite correos, y añade el dominio de GitHub Pages a:

- Authentication > URL Configuration > Redirect URLs
- Authentication > Providers > Email

El usuario administrador se define por el correo configurado en `index.html`.

## Ejecutar localmente

```bash
python3 -m http.server 4173
```

Abre `http://localhost:4173`.