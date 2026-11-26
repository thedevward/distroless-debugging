FROM cgr.dev/chainguard/python:latest

WORKDIR /app

COPY app/app.py /app/app.py
COPY app/settings.example.json /app/config/settings.wrong.json

EXPOSE 8080

CMD ["/app/app.py"]
