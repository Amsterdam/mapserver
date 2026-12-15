FROM ubuntu:24.04
LABEL maintainer="datapunt@amsterdam.nl"
ARG DEBIAN_FRONTEND=noninteractive
# build-time inputs: the public address of this environment, e.g.
# https://map.data.amsterdam.nl. It is baked into the mapfiles
# (MAP_URL_REPLACE, LEGEND_URL_REPLACE) and advertised in GetCapabilities.
# Required, with no default: a build without them fails, instead of producing
# an image that sends clients to http://localhost:8383.
ARG EXTRA_ARG1
ARG EXTRA_ARG2

ENV MAP_URL="${EXTRA_ARG1}" \
    LEGEND_URL="${EXTRA_ARG2}"

# echo domain variables used
RUN echo "Using ARGS=$EXTRA_ARG1 LEGEND_URL=$EXTRA_ARG2"
RUN echo "Using MAP_URL=$MAP_URL LEGEND_URL=$LEGEND_URL"
# Fail fast, before the package install, when the addresses are missing.
RUN : "${MAP_URL:?build arg EXTRA_ARG1 (public map address) not set}" \
    && : "${LEGEND_URL:?build arg EXTRA_ARG2 (legend address) not set}"

# ca-certificates is listed explicitly: GDAL needs the CA bundle for HTTPS
# data (/vsicurl/, /vsiaz/). curl and wget only recommend it, so
# --no-install-recommends would skip it.
RUN apt-get update -y \
    && apt-get install -y --no-install-recommends \
    apache2 \
    ca-certificates \
    cgi-mapserver \
    curl \
    gdal-bin \
    gdal-data \
    mapserver-bin \
    wget \
    && apt-get clean


# Enable these Apache modules
RUN a2enmod actions cgid headers rewrite
# rm default access log
RUN a2disconf other-vhosts-access-log

# Configure localhost in Apache
RUN echo "ServerName localhost" >> /etc/apache2/apache2.conf
RUN sed -i '/^Listen 80$/d' /etc/apache2/ports.conf

#config file
COPY mapserver.conf /usr/local/etc/
RUN echo "SetEnv MAPSERVER_CONFIG_FILE \"/usr/local/etc/mapserver.conf\"" >> /etc/apache2/apache2.conf

# apache config
RUN rm /etc/apache2/mods-enabled/alias.conf
COPY docker/conf/custom.conf /etc/apache2/conf-enabled/
COPY docker/conf/ports.conf /etc/apache2/ports.conf

COPY docker/000-default.conf /etc/apache2/sites-available/
COPY docker/docker-entrypoint.sh /bin
COPY epsg /usr/share/proj

# set apache user id matching ctr user id
RUN usermod --non-unique --uid 999 www-data
RUN groupmod -o -g 999 www-data
RUN mkdir /var/lock/apache2 && mkdir /var/run/apache2
RUN chown -R 999:999 /var/lock/apache2 && chown -R 999:999 /var/run/apache2 && chown -R 999:999 /var/log/apache2/
RUN chown -R 999:999 /srv/ && chown -R 999:999 /etc/apache2/
# maps
COPY  --chown=999:999 . /srv/mapserver/
RUN for i in /srv/mapserver/*.map; do echo $i; done

RUN : "${MAP_URL:?MAP_URL not set}" \
    && : "${LEGEND_URL:?LEGEND_URL not set}" \
    && find /srv/mapserver /srv/mapserver/referentiekaarten -maxdepth 1 -type f -name "*.map" -exec sed -i -e "s#MAP_URL_REPLACE#${MAP_URL}#g" -e "s#LEGEND_URL_REPLACE#${LEGEND_URL}#g" {} +

RUN rm -rf /srv/mapserver/private
RUN python3 /srv/mapserver/tools/make_indexjson.py /srv/mapserver/*.map > /srv/mapserver/index.json

EXPOSE 8080

USER www-data
CMD /bin/docker-entrypoint.sh
