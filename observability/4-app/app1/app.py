from flask import Flask, jsonify
import requests

app = Flask(__name__)

@app.route('/')
def home():
    app.logger.info("API 1 호출")
    return jsonify(message="Hello from API 1!")

# 추가: api1 -> api2 -> api3 순서로 호출 (트레이스 확인용)
@app.route('/chain')
def chain():
    app.logger.info("API 1 -> API 2 호출")
    r = requests.get('http://api2:5002/chain', timeout=5)
    r.raise_for_status()
    return jsonify(message="API 1", next=r.json())

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5001)
