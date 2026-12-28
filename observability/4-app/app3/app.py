from flask import Flask, jsonify
import time

app = Flask(__name__)

@app.route('/')
def home():
    app.logger.info("API 3 호출")
    return jsonify(message="Hello from API 3!")

# 추가: 일부러 1초 느리게 (트레이스에서 느린 곳 찾기용)
@app.route('/chain')
def chain():
    app.logger.warning("API 3 느린 작업 1초")
    time.sleep(1)
    return jsonify(message="API 3")

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5003)
