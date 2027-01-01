import { Form, usePage } from '@inertiajs/react';
import type { TFunction } from 'i18next';
import { useTranslation } from 'react-i18next';
import {
  AlertDialog,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogTitle,
  AlertDialogTrigger,
} from '../../components/AlertDialog';
import Button from '../../components/Button';
import TextField from '../../components/TextField';
import { routes } from '../../routes';

export default function Settings() {
  const { t } = useTranslation();

  return (
    <div className="max-w-xl space-y-12">
      <h1 className="text-2xl font-semibold">{t('settings.title')}</h1>
      <ChangeEmailSection />
      <ChangePasswordSection />
      <DeleteAccountSection />
    </div>
  );
}

Settings.layout = () => ({
  title: (t: TFunction) => t('settings.title'),
});

function ChangeEmailSection() {
  const { t } = useTranslation();
  const currentEmail = usePage().props.current_user?.email ?? '';

  return (
    <section className="space-y-4">
      <header>
        <h2 className="text-lg font-medium">{t('settings.changeEmail.title')}</h2>
        <p className="text-sm text-gray-600 dark:text-gray-400">
          {t('settings.changeEmail.current', { email: currentEmail })}
        </p>
      </header>
      <Form action={routes.settingsEmail()} method="put" disableWhileProcessing resetOnSuccess className="space-y-4">
        {({ errors, processing }) => (
          <>
            <TextField
              label={t('settings.changeEmail.newEmail')}
              name="email"
              type="email"
              autoComplete="email"
              required
              error={errors.email}
            />

            <TextField
              label={t('settings.changeEmail.currentPassword')}
              name="current_password"
              type="password"
              autoComplete="current-password"
              required
              error={errors.current_password}
            />

            <Button type="submit" disabled={processing}>
              {t('settings.changeEmail.submit')}
            </Button>
          </>
        )}
      </Form>
    </section>
  );
}

function ChangePasswordSection() {
  const { t } = useTranslation();

  return (
    <section className="space-y-4">
      <header>
        <h2 className="text-lg font-medium">{t('settings.changePassword.title')}</h2>
        <p className="text-sm text-gray-600 dark:text-gray-400">{t('settings.changePassword.warning')}</p>
      </header>
      <Form action={routes.settingsPassword()} method="put" disableWhileProcessing resetOnSuccess className="space-y-4">
        {({ errors, processing }) => (
          <>
            <TextField
              label={t('settings.changePassword.currentPassword')}
              name="current_password"
              type="password"
              autoComplete="current-password"
              required
              error={errors.current_password}
            />

            <TextField
              label={t('settings.changePassword.newPassword')}
              name="password"
              type="password"
              autoComplete="new-password"
              required
              minLength={8}
              error={errors.password}
            />

            <Button type="submit" disabled={processing}>
              {t('settings.changePassword.submit')}
            </Button>
          </>
        )}
      </Form>
    </section>
  );
}

function DeleteAccountSection() {
  const { t } = useTranslation();

  return (
    <section className="space-y-4">
      <header>
        <h2 className="text-lg font-medium">{t('settings.deleteAccount.title')}</h2>
        <p className="text-sm text-gray-600 dark:text-gray-400">{t('settings.deleteAccount.warning')}</p>
      </header>

      <AlertDialog>
        <AlertDialogTrigger asChild>
          <Button type="button" variant="dangerOutline">
            {t('settings.deleteAccount.button')}
          </Button>
        </AlertDialogTrigger>

        <AlertDialogContent>
          <AlertDialogTitle>{t('settings.deleteAccount.confirmTitle')}</AlertDialogTitle>
          <AlertDialogDescription>{t('settings.deleteAccount.confirmBody')}</AlertDialogDescription>

          <Form action={routes.settingsAccount()} method="delete" disableWhileProcessing className="mt-4 space-y-3">
            {({ errors, processing }) => (
              <>
                <TextField
                  label={t('settings.deleteAccount.passwordPlaceholder')}
                  hideLabel
                  name="password"
                  type="password"
                  autoComplete="current-password"
                  placeholder={t('settings.deleteAccount.passwordPlaceholder')}
                  required
                  error={errors.password}
                />

                <AlertDialogFooter>
                  <AlertDialogCancel asChild>
                    <Button type="button" variant="secondary">
                      {t('settings.deleteAccount.cancel')}
                    </Button>
                  </AlertDialogCancel>
                  {/*
                    A plain submit button — NOT AlertDialogAction. Radix's
                    Action closes the dialog the instant it's clicked, and
                    React flushes that unmount synchronously during the
                    click, tearing down this <Form> before the browser fires
                    its submit. Letting the form own submission fixes that: a
                    successful delete redirects to "/" (dialog goes with the
                    page); a failed one redirects back to /settings and the
                    dialog stays open to show the error.
                  */}
                  <Button type="submit" variant="danger" disabled={processing}>
                    {t('settings.deleteAccount.confirm')}
                  </Button>
                </AlertDialogFooter>
              </>
            )}
          </Form>
        </AlertDialogContent>
      </AlertDialog>
    </section>
  );
}
