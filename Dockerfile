# OPTIONAL fallback. You do NOT need this: the template embeds start.sh and uses the official image directly.
# Use it only if you'd rather bake start.sh into your own image (push to Docker Hub/GHCR, then use that image
# in the template with the start command: bash /start.sh).
FROM ghcr.io/open-webui/open-webui:ollama
COPY start.sh /start.sh
RUN chmod +x /start.sh
EXPOSE 8080 11434
CMD ["bash", "/start.sh"]
