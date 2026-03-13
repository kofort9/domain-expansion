FROM python:3.12-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    curl \
    zsh \
    && rm -rf /var/lib/apt/lists/*

# Create /opt/homebrew before dropping root
RUN mkdir -p /opt/homebrew/bin

# Create test user
RUN useradd -m -s /bin/bash testuser && \
    chown -R testuser:testuser /opt/homebrew
USER testuser
WORKDIR /home/testuser

# Set up mock commands
COPY --chown=testuser:testuser test/mocks/ /home/testuser/.local/mocks/
RUN chmod +x /home/testuser/.local/mocks/*

# Create directories that setup.sh expects
RUN mkdir -p /home/testuser/.oh-my-zsh \
             /home/testuser/.claude

# Copy plugin source
COPY --chown=testuser:testuser plugins/ /home/testuser/plugin/plugins/

# Put mocks on PATH (before everything else)
ENV PATH="/home/testuser/.local/mocks:${PATH}"
ENV HOME="/home/testuser"

# Copy and run test script
COPY --chown=testuser:testuser test/run-tests.sh /home/testuser/run-tests.sh
RUN chmod +x /home/testuser/run-tests.sh

CMD ["/home/testuser/run-tests.sh"]
