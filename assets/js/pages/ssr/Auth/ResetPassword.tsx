import { useForm } from '@inertiajs/react';
import { useTranslation } from 'react-i18next';
import Button from '../../../components/Button';
import TextField from '../../../components/TextField';
import AuthLayout from '../../../layouts/AuthLayout';
import { routes } from '../../../routes';

interface ResetPasswordProps {
  token: string;
}

export default function ResetPassword({ token }: ResetPasswordProps) {
  const { t } = useTranslation();
  const { data, setData, post, processing, errors } = useForm({
    token,
    password: '',
  });

  return (
    <AuthLayout title={t('auth.resetPassword.title')}>
      <form
        onSubmit={(e) => {
          e.preventDefault();
          post(routes.resetPassword());
        }}
        className="space-y-4"
      >
        <TextField
          label={t('auth.resetPassword.newPassword')}
          type="password"
          autoComplete="new-password"
          value={data.password}
          onChange={(value) => setData('password', value)}
          required
          minLength={8}
          error={errors.password}
        />

        <Button type="submit" disabled={processing} className="w-full">
          {t('auth.resetPassword.submit')}
        </Button>
      </form>
    </AuthLayout>
  );
}
