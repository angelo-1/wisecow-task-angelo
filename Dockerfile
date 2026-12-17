FROM debian:bookworm-slim

# Install the commands used by the original Wisecow application.
ENV PATH="/usr/games:${PATH}"
RUN apt-get update \
    && apt-get install -y --no-install-recommends bash cowsay fortune-mod fortunes-min netcat-openbsd \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --uid 10001 --create-home app

COPY wisecow.sh /app/wisecow.sh
# Handle Windows line endings inside the image.
RUN sed -i 's/\r$//' /app/wisecow.sh && chmod 0555 /app/wisecow.sh

USER 10001:10001
# Wisecow creates its response FIFO in the working directory.
WORKDIR /tmp
EXPOSE 4499
CMD ["bash", "/app/wisecow.sh"]
