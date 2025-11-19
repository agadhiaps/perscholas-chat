import React from 'react'
import Chat from '../components/Chat'
import CourseList from '../components/CourseList'

const courses = [
  { id: 1, title: 'Software Engineering Immersive', length: '12 weeks' },
  { id: 2, title: 'IT Support & Networking', length: '8 weeks' },
  { id: 3, title: 'Cybersecurity Foundations', length: '10 weeks' },
  { id: 4, title: 'Data Analytics', length: '10 weeks' }
]

export default function Home() {
  return (
    <div className="page-root">
      <header className="site-header">
        <div className="brand">
          <img src="/perscholas-logo.svg" alt="Perscholas logo" className="logo" />
          <div>
            <h1>Perscholas — Course Chat</h1>
            <p className="tag">Explore our courses and ask questions in-chat</p>
          </div>
        </div>
      </header>

      <main className="container">
        <section className="left">
          <h2>Courses</h2>
          <CourseList courses={courses} />
        </section>

        <section className="right">
          <h2>Chat</h2>
          <Chat />
        </section>
      </main>

      <footer className="site-footer">Built with ❤️ for Perscholas</footer>
    </div>
  )
}
