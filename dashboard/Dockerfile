FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    STREAMLIT_BROWSER_GATHER_USAGE_STATS=false

WORKDIR /app

COPY requirements.txt .
RUN python -m pip install --no-cache-dir -r requirements.txt \
    && useradd --create-home --uid 10001 dashboard

COPY app.py capacity_charts.py cost_charts.py database.py fulfillment_charts.py reporting.py sales_charts.py shipment_charts.py ui.py ./
COPY .streamlit/config.toml ./.streamlit/config.toml

USER dashboard
EXPOSE 8501

CMD ["python", "-m", "streamlit", "run", "app.py", "--server.address=0.0.0.0", "--server.port=8501", "--server.headless=true"]
