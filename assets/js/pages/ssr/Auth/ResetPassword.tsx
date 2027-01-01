import { Form } from '@inertiajs/react';
import type { TFunction } from 'i18next';
import { useTranslation } from 'react-i18next';
import Button from '../../../components/Button';
import TextField from '../../../components/TextField';
import { routes } from '../../../routes';

interface ResetPasswordProps {
  token: string;
}

export default function ResetPassword({ token }: ResetPasswordProps) {
  const { t } = useTranslation();

  return (
    <Form
      action={routes.resetPassword()}
      method="post"
      transform={(data) => ({ ...data, token })}
      disableWhileProcessing
      className="space-y-4"
    >
      {({ errors, processing }) => (
        <>
          <TextField
            label={t('auth.resetPassword.newPassword')}
            name="password"
            type="password"
            autoComplete="new-password"
            required
            minLength={8}
            error={errors.password}
          />

          <Button type="submit" disabled={processing} className="w-full">
            {t('auth.resetPassword.submit')}
          </Button>
        </>
      )}
    </Form>
  );
}

ResetPassword.layout = () => ({
  title: (t: TFunction) => t('auth.resetPassword.title'),
});
