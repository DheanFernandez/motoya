# MotoYa · PMV

App de mototaxis a demanda para Huamanga. Una sola app Android en Flutter con dos roles (pasajero y conductor), Supabase como backend y OpenStreetMap como mapa.

Incluye las 11 HU de prioridad Alta (HU-01 a HU-10 y HU-12) el historial de viajes (HU-13) y el viaje programado (HU-18).

**Menú lateral (ícono ☰ arriba a la izquierda), en pasajero y conductor:**
- **Mi perfil:** foto (galería o cámara), nombre y, si eres conductor, placa. Celular y tipo de cuenta solo se ven.
- **Historial de viajes** (HU-13).
- **Viajes programados** (HU-18, solo pasajero): lista de viajes pendientes con opción de cancelar.
- **Seguridad** (solo pasajero): contacto de emergencia con botón para llamar, y números de emergencia (105, 106, 116).
- **Cerrar sesión** (desactivado mientras hay un viaje en curso).

El pasajero ve la foto del conductor que lo recoge, y el conductor ve la del pasajero.

**Viaje programado (HU-18):** al elegir el destino, el pasajero puede tocar **Programar** en vez de **Confirmar** y elegir día y hora (mínimo 15 minutos, máximo 7 días). 10 minutos antes, el servidor busca solo al conductor más cercano, aunque la app esté cerrada. Si no hay nadie, sigue intentando hasta 5 minutos después de la hora. Al abrir la app, el pasajero ve el viaje en curso.

## Guía rápida (unos 20 minutos)

### 1. Crear el proyecto en Supabase
1. Entra a https://supabase.com, inicia sesión con GitHub y pulsa **New project**. Nombre: `motoya`. Región: la más cercana (São Paulo). Guarda la contraseña de la base de datos.
2. Espera a que termine de crearse (1 o 2 minutos).

### 2. Ejecutar el script SQL
1. En el menú izquierdo abre **SQL Editor** y pulsa **New query**.
2. Copia todo el contenido de [`supabase/motoya_schema.sql`](supabase/motoya_schema.sql), pégalo y pulsa **Run**. Debe decir *Success. No rows returned*.
   - Si Supabase avisa de "operaciones destructivas", confirma: el script borra y recrea solo las tablas de MotoYa. Se puede ejecutar de nuevo cuando quieras (borra los datos de prueba).
   - El script ya incluye el perfil, el contacto de emergencia y el bucket `avatares` para las fotos.
   - **¿Ya tenías la base creada y no quieres borrar los datos?** Ejecuta solo los archivos de [`supabase/migraciones/`](supabase/migraciones/) en orden (`001_…`, `002_…`, `003_…`). Se pueden repetir sin problema.

### 3. Desactivar la confirmación por correo
**Authentication → Sign In / Providers → Email** y desactiva **Confirm email**. Guarda.
(La app usa celular + contraseña; por dentro crea un correo `celular@motoya.app` que nunca recibe mensajes.)

### 4. Pegar las claves en la app
1. En Supabase pulsa el botón **Connect** (arriba) o ve a **Project Settings → API Keys**.
2. Copia la **Project URL** y la **Publishable key** (o la *anon key* de la pestaña Legacy). **Nunca** la `service_role` / `secret`.
3. Ábrelas en `lib/config.dart`:
   ```dart
   const String kSupabaseUrl = 'https://xxxx.supabase.co';
   const String kSupabaseKey = 'sb_publishable_...';
   ```

### 5. Ejecutar en el celular
En la carpeta del proyecto (PowerShell):
```powershell
flutter pub get        # también después de actualizar el código (se agregó image_picker)
flutter run            # con el celular conectado por USB
```
Para la APK de la demo:
```powershell
flutter build apk --release
# queda en build\app\outputs\flutter-apk\app-release.apk
```
Pásala por WhatsApp o cable a los 2 celulares e instálala.

### 6. Prueba de la demo (2 celulares)
1. **Celular A:** Regístrate como **Conductor** (placa + N.° de autorización). Activa **Disponible** y acepta el permiso de ubicación.
2. **Celular B:** Regístrate como **Pasajero**. Toca el mapa para marcar el destino, revisa la tarifa y pulsa **Confirmar MotoYa**.
3. En A aparece la solicitud con un contador de 20 s. **Aceptar** → **Llegué** → **Iniciar viaje** → **Finalizar viaje**.
4. En B se ven los datos del conductor, el mototaxi moviéndose y cada estado. Al final, califica con estrellas.
5. Prueba de L2 con 3 celulares: con 2 conductores, si el más cercano rechaza o deja pasar 20 s, la solicitud pasa al otro.

Los dos celulares deben estar a menos de 2 km. La app del conductor debe quedar abierta en primer plano.

## Ver los datos (para el informe)
En **SQL Editor**:
```sql
select * from viajes order by creado_en desc;           -- horas de cada estado (HU-08)
select avg(seg_hasta_aceptar), avg(seg_espera_llegada), count(*), sum(comision)
  from metricas_viajes where estado = 'finalizado';      -- tiempos de espera y comisión 5 %
```

## Supuestos tomados (se pueden cambiar)
- **Tarifa:** S/ 2,00 base + S/ 1,00 por km, mínimo S/ 3,00, con distancia Haversine × 1,3. Si cambias los montos, cámbialos en `lib/config.dart` **y** en `calcular_tarifa()` del SQL (la tarifa final la calcula el servidor).
- **Destino:** se elige tocando el mapa (sin buscador de direcciones).
- **Login:** celular + contraseña (correo interno `celular@motoya.app`). El celular debe tener 9 dígitos y empezar con 9.
- **Asignación (HU-12):** conductor disponible más cercano a menos de 2 km, que haya enviado su ubicación en los últimos 2 minutos, que no esté en otro viaje y que no haya rechazado esa solicitud. El contador de 20 s corre en la app del pasajero, y el servidor lo vuelve a comprobar.
- **Reloj del servidor (pg_cron):** cada 15 s lanza los viajes programados, pasa al siguiente conductor si uno no responde en 25 s (aunque la app del pasajero esté cerrada) y reintenta los programados sin conductor. Revísalo con `select * from cron.job_run_details order by start_time desc limit 10;`.
- **Viaje programado sin notificaciones push:** el pasajero ve el conductor asignado al abrir la app. El origen es donde está el pasajero al programar.
- **Ubicación del conductor:** se envía cada 7 s mientras está disponible o en un viaje, con la app abierta (sin segundo plano).
- **Cancelar:** se agregó un botón para cancelar la búsqueda (es de la HU-16, pero ayuda en la demo).
- **Comisión:** 5 % de la tarifa, guardada en `viajes.comision` al finalizar. El pago es fuera de la app.
- **Fotos de perfil:** bucket público `avatares` de Supabase Storage, en `avatares/<id del usuario>/avatar.jpg`. Se reducen a 600 px y se comprimen antes de subir (límite 2 MB). Cada usuario solo puede escribir en su carpeta. Las URLs son públicas, pero no se pueden adivinar sin el id.
- **Seguridad:** RLS activado. La app solo puede leer sus propios viajes y cambia los estados mediante funciones del servidor.

## Estructura
```
lib/
  config.dart                 claves de Supabase y tarifas
  main.dart                   inicio y control de sesión
  services/                   Supabase, GPS, Haversine y tarifa
  widgets/                    mapa, menú lateral, avatar y componentes comunes
  screens/login_screen.dart   HU-01
  screens/registro_screen.dart HU-01, HU-02
  screens/pasajero/           HU-04, 05, 07, 08, 09, 10
  screens/conductor/          HU-03, 06, 08
  screens/historial_screen.dart HU-13 (pasajero y conductor)
  screens/pasajero/programar.dart HU-18 (elegir hora y viajes programados)
  screens/perfil_screen.dart  Mi perfil (datos y foto)
  screens/seguridad_screen.dart contacto de emergencia (pasajero)
supabase/motoya_schema.sql    tablas, asignación (HU-12), RLS, Realtime, perfil y fotos
supabase/migraciones/         cambios para una base ya creada (sin borrar datos)
```

## Problemas comunes
- **"No se encontró tu perfil":** el script SQL no se ejecutó completo. Ejecútalo de nuevo y vuelve a registrarte.
- **"Cuenta creada, pero falta desactivar Confirm email":** paso 3.
- **"Email address is invalid":** cambia `kDominioCorreo` en `lib/config.dart` (por ejemplo a `motoya.com`).
- **No llega la solicitud:** el conductor debe tener **Disponible** activo, el GPS encendido y estar a menos de 2 km.
- **"No se pudo subir la foto":** falta ejecutar `supabase/migraciones/002_foto_perfil.sql` (crea el bucket `avatares`).
- **"Could not find the function programar_viaje"** o **"extension pg_cron is not available":** falta ejecutar `supabase/migraciones/003_viaje_programado.sql`. Si pg_cron da error, actívalo en **Database → Extensions → pg_cron** y vuelve a ejecutarlo.
- **"Could not find the function actualizar_perfil":** falta ejecutar `supabase/migraciones/001_perfil_contacto.sql`.
- **El mapa sale gris:** revisa la conexión a internet del celular.
