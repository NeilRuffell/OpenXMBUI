# Deploying

If you would like to build and deploy OpenXMBUI to a remote system,
the `Makefile` can help make this easier.

First, in the OpenXMBUI project directory, create a `settings.mk`
file with the SSH user and host you want to deploy to:


```make title="settings.mk"
SSH_USER = gamer
SSH_HOST = 192.168.0.26
SYSEXT_ID = chimeraos
SYSEXT_VERSION_ID = 44
```

Replace the values in this file with the appropriate ones for your
remote device.

You can now build and deploy OpenXMBUI using the following:

```bash
make deploy-ext
```
