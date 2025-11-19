import React, { useState, useRef, useEffect } from 'react'

export default function Chat() {
  const [messages, setMessages] = useState([
    { id: 1, author: 'Bot', text: 'Welcome! Ask about any course.' }
  ])
  const [value, setValue] = useState('')
  const endRef = useRef(null)

  useEffect(() => {
    endRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [messages])

  function send() {
    if (!value.trim()) return
    const next = { id: Date.now(), author: 'You', text: value.trim() }
    setMessages(prev => [...prev, next, { id: Date.now()+1, author: 'Bot', text: `Echo: ${value.trim()}` }])
    setValue('')
  }

  function onKey(e) {
    if (e.key === 'Enter') send()
  }

  return (
    <div className="chat-root">
      <div className="messages">
        {messages.map(m => (
          <div key={m.id} className={`msg ${m.author === 'You' ? 'me' : 'bot'}`}>
            <div className="author">{m.author}</div>
            <div className="text">{m.text}</div>
          </div>
        ))}
        <div ref={endRef} />
      </div>

      <div className="input-row">
        <input
          value={value}
          onChange={e => setValue(e.target.value)}
          onKeyDown={onKey}
          placeholder="Type a question about a course..."
        />
        <button onClick={send}>Send</button>
      </div>
    </div>
  )
}
