#!/usr/bin/env python3
"""Generate a podcast episode title and description from a transcript.

Reads transcript from stdin, outputs JSON with 'title', 'description', and 'links'.
"""

import json
import sys
from openai import OpenAI

SYSTEM_PROMPT = """You generate titles and descriptions for the Code with Jason podcast.

Here are example titles to match the style:
- "How I Built SaturnCI (Starring JP Camara)"
- "Kody Kendall, Co-Founder and CEO of LlamaPress AI"
- "Steve Pike, Co-Founder of Infield"
- "Miles Woodroffe, CTO of Mindful Chef"
- "TDD and AI with Paul Hammond"

Title rules:
- Do NOT include an episode number (that will be added separately)
- If the guest has a notable role/company, include it
- If there's a clear topic, you can lead with that
- Keep it concise

Description rules:
- First person (Jason's perspective)
- Max 50 words
- Present tense
- Must start with "In this episode I talk with <guest name>..."
- Do NOT include links in the description text

Links:
- Extract any relevant links mentioned in the conversation (company websites, projects, tools, guest's social media, etc.)
- Return them as a list of objects with 'label' and 'url' keys

Respond with JSON only with keys 'title', 'description', and 'links'. No markdown code blocks."""

def main():
    transcript = sys.stdin.read()
    client = OpenAI()

    response = client.chat.completions.create(
        model="gpt-4o",
        response_format={"type": "json_object"},
        messages=[
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": f"Generate a title, description, and links for this podcast episode.\n\nTranscript:\n{transcript}"}
        ]
    )

    result = json.loads(response.choices[0].message.content)
    links = result.get("links", [])
    links.append({"label": "Nonsense Monthly", "url": "https://www.nonsensemonthly.com/"})
    result["links"] = links
    print(json.dumps(result))

if __name__ == "__main__":
    main()
