import { type InputHTMLAttributes, useId } from 'react';

interface TextFieldProps extends Omit<InputHTMLAttributes<HTMLInputElement>, 'id' | 'value' | 'onChange'> {
  label: string;
  /** Omit `value`/`onChange` for uncontrolled inputs inside Inertia's `<Form>` (pass `name`). */
  value?: string;
  onChange?: (value: string) => void;
  /** Server validation message for this field (`errors.<field>`). */
  error?: string;
  /** Keep the label for screen readers only, when the surrounding UI already names the field. */
  hideLabel?: boolean;
}

const inputClass =
  'w-full rounded border border-gray-300 dark:border-gray-700 bg-white dark:bg-gray-900 px-3 py-2 text-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-primary aria-invalid:border-red-600';

/**
 * The one form text input: label, input and error message, wired together for
 * assistive tech (`htmlFor`, `aria-invalid`, `aria-describedby`). Works both
 * uncontrolled (with Inertia's `<Form>` and `name`) and controlled (`value` +
 * `onChange` with `useForm`). Pages use this instead of a raw `<input>`.
 */
export default function TextField({
  label,
  value,
  onChange,
  error,
  hideLabel = false,
  className = '',
  'aria-describedby': describedBy,
  ...rest
}: TextFieldProps) {
  const id = useId();
  const errorId = `${id}-error`;
  // Keep a caller's own description (e.g. hint text) alongside the error.
  const describedByIds = [describedBy, error ? errorId : undefined].filter(Boolean).join(' ') || undefined;

  return (
    <div className={className}>
      <label htmlFor={id} className={hideLabel ? 'sr-only' : 'mb-1 block text-sm'}>
        {label}
      </label>
      <input
        id={id}
        value={value}
        onChange={onChange ? (e) => onChange(e.target.value) : undefined}
        className={inputClass}
        aria-invalid={error ? true : undefined}
        aria-describedby={describedByIds}
        {...rest}
      />
      {error ? (
        <p id={errorId} className="mt-1 text-sm text-red-600">
          {error}
        </p>
      ) : null}
    </div>
  );
}
