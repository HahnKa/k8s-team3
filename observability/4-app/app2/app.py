from flask import Flask, jsonify
import requests

app = Flask(__name__)

@app.route('/')
def home():
    app.logger.info("API 2 호출")
    return jsonify(message="Hello from API 2!")

# 추가: api3를 호출
@app.route('/chain')
def chain():
    app.logger.info("API 2 -> API 3 호출")
    r = requests.get('http://api3:5003/chain', timeout=5)
    r.raise_for_status()
    return jsonify(message="API 2", next=r.json())

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5002)
