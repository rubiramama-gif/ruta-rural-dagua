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

### Ingreso de administrador

En la pantalla de acceso, inicia sesión con `rubiramama@gmail.com` y la contraseña de esa cuenta de Supabase. No hay una contraseña predeterminada. Si la cuenta todavía no existe, créala desde la app con ese correo y confirma el correo si Supabase lo solicita. La base de datos asigna el rol de administrador a esa dirección; escoger “Conductor” o “Pasajero” no concede permisos administrativos.

### Fotos y galería

Vuelve a ejecutar `supabase/schema.sql` en el editor SQL de Supabase después de actualizar la app. El script es idempotente y configura los campos y buckets para fotos de perfil/vehículo. Cada usuario puede cargar su foto; los conductores también registran placa e imagen del vehículo. La galería de inicio se administra desde **Inicio > Galería de inicio**.

La galería de imágenes, videos y PDF se guarda en el navegador/dispositivo mediante IndexedDB y no se sincroniza entre dispositivos. Los videos MP4/WebM/OGG pueden pesar hasta 50 MB; imágenes y PDF, hasta 10 MB. En Inicio y en Administración se pueden revisar con vista previa y navegar con el carrusel, que muestra varios archivos a la vez. Desde **Inicio > Galería de inicio**, el administrador puede eliminar archivos; la eliminación afecta al navegador/dispositivo donde se hizo.

### Mapa, disponibilidad y contacto

Después de ejecutar `supabase/schema.sql`, ejecuta también `supabase/migrations/20261216000000_live_map_whatsapp.sql` en el editor SQL de Supabase. Esta migración agrega disponibilidad GPS, solicitudes dirigidas a un conductor y permisos para que los usuarios aprobados consulten los datos de contacto necesarios para WhatsApp. No requiere claves nuevas ni cambios en GitHub Pages.

Todos los usuarios aprobados pueden ver vehículos disponibles en el mapa. Los conductores aprobados activan **Compartir GPS y aparecer disponible** desde Inicio; solo aparecerán si han actualizado su ubicación recientemente. Los pasajeros pueden seleccionar un vehículo o enviar una solicitud abierta para que la acepte el primer conductor. El navegador debe permitir la ubicación y la app debe permanecer abierta: la ubicación en segundo plano no está garantizada. El WhatsApp se abre en una pestaña aparte usando el número guardado en el perfil.

## Ejecutar localmente

```bash
python3 -m http.server 4173
```

Abre `http://localhost:4173`.