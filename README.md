infoboard
=========

A rotaterscript for our infoboards shown on the big screen tv on the
wall

Internal documentation is on
[Confluence](https://reload.atlassian.net/wiki/x/AoBhF).

## File permissions

In order for the admin script to save the configuration, the web
server user needs write permission to the `config.yml` file.

## Docker container

To persist the configuration across container restarts, mount in the
config.yml file:

``` shell
docker run -v $PWD/config.yml:/srv/config.yml infoboard:latest
```

## Kiosk

The `kiosk/` directory holds the configuration of the Raspberry Pi
that shows the board on the TV, laid out by its path on the device.
See `kiosk/home/reload/README_RELOAD.txt` for how it is set up.
