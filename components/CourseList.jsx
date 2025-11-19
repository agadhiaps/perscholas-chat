import React from 'react'

export default function CourseList({ courses = [] }) {
  return (
    <div className="course-list">
      {courses.map(c => (
        <div key={c.id} className="course-card">
          <div className="course-title">{c.title}</div>
          <div className="course-meta">{c.length}</div>
          <button className="apply">Learn more</button>
        </div>
      ))}
    </div>
  )
}
