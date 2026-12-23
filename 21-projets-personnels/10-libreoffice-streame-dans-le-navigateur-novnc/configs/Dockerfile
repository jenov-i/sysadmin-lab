# Dockerfile — LibreOffice (application métier) avec streaming noVNC
# Extrait du rapport « Virtualisation et Streaming d’Applications Métiers », p. 10
FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=Africa/Brazzaville

RUN apt-get update && apt-get install -y \
    xfce4 xfce4-terminal xfce4-taskmanager \
    x11vnc \
    xvfb \
    novnc \
    websockify \
    libreoffice \
    libreoffice-l10n-fr \
    libreoffice-help-fr \
    dbus-x11 \
    locales \
    && locale-gen fr_FR.UTF-8 \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

ENV DISPLAY=:1
ENV SCREEN_GEOMETRY=1280x720x24
ENV VNC_PORT=5900
ENV NOVNC_PORT=6080
ENV LANG=fr_FR.UTF-8

COPY start.sh /start.sh
RUN chmod +x /start.sh

EXPOSE 5900 6080
CMD ["/start.sh"]
