FROM python:3.12-slim

WORKDIR /app
COPY app/app.py /app/app.py
COPY app/settings.example.json /app/config/settings.json

EXPOSE 8080
CMD ["python", "/app/app.py"]