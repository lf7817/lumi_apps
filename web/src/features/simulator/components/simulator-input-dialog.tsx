import { useEffect, useRef, useState, type FormEvent } from 'react'
import type { SimulatorController } from '../model/simulator-controller'
import type { SimulatorInputPrompt } from '../model/types'

interface SimulatorInputDialogProps {
  controller: SimulatorController
  prompt: SimulatorInputPrompt
}

export function SimulatorInputDialog({
  controller,
  prompt,
}: SimulatorInputDialogProps) {
  const [value, setValue] = useState(prompt.value)
  const inputRef = useRef<HTMLInputElement>(null)

  useEffect(() => {
    inputRef.current?.focus()
    inputRef.current?.select()
  }, [])

  const submit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    controller.finishInput(true, value)
  }

  return (
    <div
      className="modal"
      role="dialog"
      aria-modal="true"
      aria-labelledby="lumi-simulator-input-title"
      onPointerDown={(event) => {
        if (event.target === event.currentTarget) {
          controller.finishInput(false, '')
        }
      }}
    >
      <form className="modal-card" onSubmit={submit}>
        <h2 id="lumi-simulator-input-title">{prompt.title}</h2>
        <input
          ref={inputRef}
          type={prompt.password ? 'password' : 'text'}
          value={value}
          onChange={(event) => setValue(event.target.value)}
          placeholder={prompt.placeholder}
          maxLength={prompt.maxLength > 0 ? prompt.maxLength : undefined}
          autoComplete="off"
        />
        <div className="modal-actions">
          <button
            type="button"
            onClick={() => controller.finishInput(false, '')}
          >
            取消
          </button>
          <button type="submit" className="primary">
            确定
          </button>
        </div>
      </form>
    </div>
  )
}
