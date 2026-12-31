# Adds the Unraid model dropdown (entrypoint.sh) on top of the image upstream's docker/build.sh made.
ARG IMAGE
FROM ${IMAGE}
COPY entrypoint.sh /opt/strata/unraid-entrypoint.sh
COPY diagnose.sh profiles.sh /opt/strata/
COPY strata-clean /usr/local/bin/strata-clean
RUN chmod 0755 /opt/strata/unraid-entrypoint.sh /usr/local/bin/strata-clean
ENTRYPOINT ["/usr/bin/tini", "--", "/opt/strata/unraid-entrypoint.sh"]
CMD ["run"]
# Upstream's engine downloads need AVX2 and would replace ours at the first model setup (STRATA_NO_AUTO_UPDATE does not
# cover that path). An unreadable feed keeps the engines of this image; they are updated with the image only.
ENV STRATA_UPDATE_FEED=/nonexistent
