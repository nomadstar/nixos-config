# Claves públicas de KWallet

Cada archivo `*.asc` contiene la identidad pública y la subclave de cifrado de
una clave. Genera o actualiza esos archivos con `./actualizar --gpg`, que
exporta las claves privadas locales de forma mínima y luego tú haces commit.
Para retirar una clave, revócala con `./actualizar --gpg-nuke` (todas las de
este equipo) o `--gpg-hard-nuke` (además las de otros equipos, que solo se pueden
revocar con un certificado guardado en `keys/revocations/<HUELLA>.rev`; esos
certificados no se suben a git, cópialos desde tu USB). Ambas acciones son
irreversibles y piden confirmación escrita. Después haz commit de `keys/` y
conserva el archivo; el aviso diario detecta las claves revocadas. Si ya no
la necesitas en el repositorio, borra su `.asc`. La clave privada permanece en el llavero local de GnuPG. Guarda una
copia de seguridad cifrada de la clave privada fuera del equipo. La frase de
contraseña por sí sola no permite reconstruirla.

## Avisos

En cada equipo, el servicio de usuario `kwallet-expiry` comprueba
la huella de cada clave pública del repositorio (solo si su mitad privada existe en ese equipo) contra el llavero local al
iniciar Hyprland y cada día a las 12:00. Mako muestra avisos desde 30 días
antes del primer vencimiento de la clave principal o sus subclaves de cifrado.

```bash
systemctl --user status kwallet-expiry.timer
systemctl --user start kwallet-expiry.service
journalctl --user -u kwallet-expiry.service -n 10
```

## Renovar sin cambiar de clave

Desde la raíz del repositorio, comprueba las huellas y fechas antes de renovar.
La renovación conserva la huella y permite seguir usando las mismas carteras.

```bash
gpg --show-keys --with-subkey-fingerprint keys/kwallet-public.asc
gpg --list-secret-keys --with-subkey-fingerprint
```

Sustituye HUELLA por la huella completa de la clave principal verificada.
El segundo comando renueva todas sus subclaves vigentes y no revocadas.
Si una ya venció, indica su huella completa en lugar del asterisco.

```bash
gpg --quick-set-expire HUELLA 2y
gpg --quick-set-expire HUELLA 2y '*'
gpg --list-keys --with-subkey-fingerprint HUELLA
```

Actualiza la copia pública con el mismo filtro de identidad. Verifica el
archivo temporal antes de reemplazar la copia anterior.

```bash
gpg --armor --export-options export-minimal \
  --export-filter 'keep-uid=mbox = ignacio.zamoram@mail.udp.cl' \
  --export HUELLA > keys/renovada.asc
gpg --show-keys --with-subkey-fingerprint keys/renovada.asc
```

Si las huellas, el correo y las fechas son correctos, ejecuta
`mv keys/renovada.asc keys/kwallet-public.asc`. Conserva fuera del repositorio
las claves privadas, los certificados de revocación y las carteras.
