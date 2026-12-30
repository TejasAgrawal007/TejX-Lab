FROM public.ecr.aws/d3j8x8q7/olympus-base-typescript:latest
WORKDIR /app
COPY . .
ENV NODE_ENV=development CI=1 HUSKY=0 REDOCLY_TELEMETRY=off npm_config_update_notifier=false
RUN git config --system --add safe.directory '*' \
 && npm ci --include=dev --ignore-scripts --no-audit --no-fund \
 && npm run compile \
 && chmod -R a+rwX /app \
 && chmod -R go-w /app/node_modules \
 && mkdir -p /app/node_modules/.vite /app/node_modules/.vite-temp /out \
 && chmod 1777 /app/node_modules/.vite /app/node_modules/.vite-temp /out
CMD ["/bin/bash"]
