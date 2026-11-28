import { useForm, usePage } from '@inertiajs/react';
import { useState } from 'react';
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
import AppLayout from '../../layouts/AppLayout';
import { routes } from '../../routes';

export default function Settings() {
  const { t } = useTranslation();

  return (
    <AppLayout title={t('settings.title')}>
      <div className="max-w-xl space-y-12">
        <h1 className="text-2xl font-semibold">{t('settings.title')}</h1>
        <ChangeEmailSection />
        <ChangePasswordSection />
        <DeleteAccountSection />
      </div>
    </AppLayout>
  );
}

function ChangeEmailSection() {
  const { t } = useTranslation();
  const currentEmail = usePage().props.current_user?.email ?? '';
  const { data, setData, put, processing, errors, reset } = useForm({
    current_password: '',
    email: '',
  });

  return (
    <section className="space-y-4">
      <header>
        <h2 className="text-lg font-medium">{t('settings.changeEmail.title')}</h2>
        <p className="text-sm text-gray-600 dark:text-gray-400">
          {t('settings.changeEmail.current', { email: currentEmail })}
        </p>
      </header>
      <form
        onSubmit={(e) => {
          e.preventDefault();
          put(routes.settingsEmail(), { onSuccess: () => reset() });
        }}
        className="space-y-4"
      >
        <TextField
          label={t('settings.changeEmail.newEmail')}
          type="email"
          autoComplete="email"
          value={data.email}
          onChange={(value) => setData('email', value)}
          required
          error={errors.email}
        />

        <TextField
          label={t('settings.changeEmail.currentPassword')}
          type="password"
          autoComplete="current-password"
          value={data.current_password}
          onChange={(value) => setData('current_password', value)}
          required
          error={errors.current_password}
        />

        <Button type="submit" disabled={processing}>
          {t('settings.changeEmail.submit')}
        </Button>
      </form>
    </section>
  );
}

function ChangePasswordSection() {
  const { t } = useTranslation();
  const { data, setData, put, processing, errors, reset } = useForm({
    current_password: '',
    password: '',
  });

  return (
    <section className="space-y-4">
      <header>
        <h2 className="text-lg font-medium">{t('settings.changePassword.title')}</h2>
        <p className="text-sm text-gray-600 dark:text-gray-400">{t('settings.changePassword.warning')}</p>
      </header>
      <form
        onSubmit={(e) => {
          e.preventDefault();
          put(routes.settingsPassword(), { onSuccess: () => reset() });
        }}
        className="space-y-4"
      >
        <TextField
          label={t('settings.changePassword.currentPassword')}
          type="password"
          autoComplete="current-password"
          value={data.current_password}
          onChange={(value) => setData('current_password', value)}
          required
          error={errors.current_password}
        />

        <TextField
          label={t('settings.changePassword.newPassword')}
          type="password"
          autoComplete="new-password"
          value={data.password}
          onChange={(value) => setData('password', value)}
          required
          minLength={8}
          error={errors.password}
        />

        <Button type="submit" disabled={processing}>
          {t('settings.changePassword.submit')}
        </Button>
      </form>
    </section>
  );
}

function DeleteAccountSection() {
  const { t } = useTranslation();
  const [open, setOpen] = useState(false);
  const {
    data,
    setData,
    delete: destroy,
    processing,
    errors,
    reset,
  } = useForm({
    password: '',
  });

  return (
    <section className="space-y-4">
      <header>
        <h2 className="text-lg font-medium">{t('settings.deleteAccount.title')}</h2>
        <p className="text-sm text-gray-600 dark:text-gray-400">{t('settings.deleteAccount.warning')}</p>
      </header>

      <AlertDialog
        open={open}
        onOpenChange={(next) => {
          setOpen(next);
          if (!next) {
            reset();
          }
        }}
      >
        <AlertDialogTrigger asChild>
          <Button type="button" variant="dangerOutline">
            {t('settings.deleteAccount.button')}
          </Button>
        </AlertDialogTrigger>

        <AlertDialogContent>
          <AlertDialogTitle>{t('settings.deleteAccount.confirmTitle')}</AlertDialogTitle>
          <AlertDialogDescription>{t('settings.deleteAccount.confirmBody')}</AlertDialogDescription>

          <form
            onSubmit={(e) => {
              e.preventDefault();
              destroy(routes.settingsAccount());
            }}
            className="mt-4 space-y-3"
          >
            <TextField
              label={t('settings.deleteAccount.passwordPlaceholder')}
              hideLabel
              type="password"
              autoComplete="current-password"
              value={data.password}
              onChange={(value) => setData('password', value)}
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
                React 18 flushes that unmount synchronously during the
                click, tearing down this <form> before the browser fires
                its submit. The result is a confirm button that closes the
                dialog without ever deleting. Letting the form own
                submission fixes that: a successful destroy() redirects to
                "/" (dialog goes with the page); a failed one redirects
                back to /settings and the dialog stays open to show the
                error.
              */}
              <Button type="submit" variant="danger" disabled={processing}>
                {t('settings.deleteAccount.confirm')}
              </Button>
            </AlertDialogFooter>
          </form>
        </AlertDialogContent>
      </AlertDialog>
    </section>
  );
}
