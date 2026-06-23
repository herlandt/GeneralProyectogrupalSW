#!/bin/bash
# Crea cuentas DEMO en el backend desplegado (corre DENTRO de la EC2, vía SSM).
#   - admin@tesisguard.com  (ADMINISTRADOR)
#   - estudiante@tesisguard.com (ESTUDIANTE) con suscripción ACTIVA (para probar sin Stripe)
# Contraseña de ambas: Tesis1234. Idempotente (no duplica).
set -e
API=http://localhost:8000/api/v1
DB="docker exec tesisguard-db-1 psql -U tesisguard -d tesisguard -v ON_ERROR_STOP=1"

echo "== registro admin =="
curl -s -o /dev/null -w "%{http_code}\n" -X POST $API/auth/register \
  -H "Content-Type: application/json" \
  -d '{"nombre":"Admin Demo","email":"admin@tesisguard.com","password":"Tesis1234"}'

echo "== registro estudiante =="
curl -s -o /dev/null -w "%{http_code}\n" -X POST $API/auth/register \
  -H "Content-Type: application/json" \
  -d '{"nombre":"Estudiante Demo","email":"estudiante@tesisguard.com","password":"Tesis1234"}'

echo "== promover admin + plan + suscripcion activa =="
$DB -c "
UPDATE usuario SET rol='ADMINISTRADOR' WHERE email='admin@tesisguard.com';
INSERT INTO plan_suscripcion (nombre,precio,moneda,periodo_dias,activo,created_at,updated_at)
  SELECT 'Plan Demo',9.99,'USD',365,true,now(),now()
  WHERE NOT EXISTS (SELECT 1 FROM plan_suscripcion WHERE nombre='Plan Demo');
INSERT INTO suscripcion (usuario_id,plan_id,estado,fecha_inicio,fecha_fin,created_at,updated_at)
  SELECT u.id,p.id,'ACTIVA',now(),(now()+interval '365 days')::timestamp,now(),now()
  FROM usuario u, plan_suscripcion p
  WHERE u.email='estudiante@tesisguard.com' AND p.nombre='Plan Demo'
    AND NOT EXISTS (SELECT 1 FROM suscripcion s WHERE s.usuario_id=u.id AND s.estado='ACTIVA');
"

echo "== estado final =="
$DB -c "SELECT email, rol FROM usuario ORDER BY id;"
$DB -c "SELECT u.email, s.estado, s.fecha_fin::date FROM suscripcion s JOIN usuario u ON u.id=s.usuario_id;"

echo "== prueba de login admin =="
curl -s -X POST $API/auth/login -H "Content-Type: application/x-www-form-urlencoded" \
  -d "username=admin@tesisguard.com&password=Tesis1234" -o /dev/null -w "login http %{http_code}\n"
echo DONE-SEED
