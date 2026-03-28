FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt

COPY fetch_json /app/fetch_json
RUN chmod +x /app/fetch_json

ENTRYPOINT ["python", "/app/fetch_json"]
