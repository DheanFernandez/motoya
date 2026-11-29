// ===================== CONFIGURACIÓN DE MOTOYA =====================
// 1) Pega aquí los datos de tu proyecto Supabase:
//    Supabase > Project Settings > API (o "Data API" / "API Keys")
//    NUNCA pongas aquí la clave "service_role".
const String kSupabaseUrl = 'https://bfmcxuckgfaqafdlgrgi.supabase.co';
//    Sirve la "Publishable key" (sb_publishable_...) o la "anon key" (eyJ...).
const String kSupabaseKey = 'sb_publishable_S8Ey_YjA0w7zaP484vez3A_CvMQesOR';

// 2) Tarifa (debe coincidir con calcular_tarifa() del script SQL)
const double kTarifaBase = 2.00; // S/
const double kTarifaPorKm = 1.00; // S/ por km
const double kTarifaMinima = 3.00; // S/
const double kFactorCalles = 1.3; // distancia en línea recta × 1.3
const double kComision = 0.05; // 5 %

// 3) Otros parámetros
const int kSegundosOferta = 20; // tiempo para aceptar una solicitud
const int kSegundosUbicacion = 7; // cada cuánto envía su ubicación el conductor
// El login usa celular + contraseña. Internamente se crea un correo
// "<celular>@<dominio>" (no se envía ningún correo).
const String kDominioCorreo = 'motoya.app';

// Centro de Huamanga (Plaza de Armas) si aún no hay GPS
const double kLatInicial = -13.1588;
const double kLngInicial = -74.2239;
