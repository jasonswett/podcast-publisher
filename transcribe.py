#!/usr/bin/env python3
"""Transcribe an audio file using OpenAI's Whisper API.

Handles files over 25MB by splitting into chunks.
Outputs the transcript to stdout.
"""

import os
import sys
import subprocess
import tempfile
from openai import OpenAI

MAX_SIZE_MB = 24

def get_duration(filepath):
    result = subprocess.run(
        ["ffprobe", "-v", "quiet", "-show_entries", "format=duration",
         "-of", "default=noprint_wrappers=1:nokey=1", filepath],
        capture_output=True, text=True
    )
    return float(result.stdout.strip())

def compress_audio(input_path, output_path):
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "warning", "-i", input_path,
         "-ac", "1", "-ar", "16000", "-b:a", "48k", output_path],
        check=True
    )

def split_audio(input_path, chunk_duration, output_dir):
    duration = get_duration(input_path)
    chunks = []
    start = 0
    i = 0
    while start < duration:
        chunk_path = os.path.join(output_dir, f"chunk_{i}.mp3")
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "warning", "-i", input_path,
             "-ss", str(start), "-t", str(chunk_duration),
             "-ac", "1", "-ar", "16000", "-b:a", "48k", chunk_path],
            check=True
        )
        chunks.append(chunk_path)
        start += chunk_duration
        i += 1
    return chunks

def transcribe_file(client, filepath):
    with open(filepath, "rb") as f:
        response = client.audio.transcriptions.create(
            model="whisper-1",
            file=f,
            response_format="text"
        )
    return response

def main():
    input_path = sys.argv[1]
    client = OpenAI()

    with tempfile.TemporaryDirectory() as tmpdir:
        compressed = os.path.join(tmpdir, "compressed.mp3")
        compress_audio(input_path, compressed)

        size_mb = os.path.getsize(compressed) / (1024 * 1024)

        if size_mb <= MAX_SIZE_MB:
            transcript = transcribe_file(client, compressed)
        else:
            # Split into 10-minute chunks
            chunks = split_audio(input_path, 600, tmpdir)
            parts = []
            for chunk in chunks:
                parts.append(transcribe_file(client, chunk))
            transcript = "\n".join(parts)

    print(transcript)

if __name__ == "__main__":
    main()
