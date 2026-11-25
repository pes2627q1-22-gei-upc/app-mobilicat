class AppStrings {
  static const Map<String, Map<String, String>> _translations = {
    'ca': {
      'profile': 'Perfil',
      'edit_profile': 'Editar perfil',
      'preferences': 'Preferències',
      'logout': 'Tancar sessió',
      'bio': 'Bio',
      'birthday': 'Data de naixement',
      'email': 'Correu electrònic',
      'no_bio': 'Encara no has escrit res sobre tu.',
      'no_birthday': 'Sense indicar',
      'logout_title': 'Tancar sessió',
      'logout_confirm': 'Segur que vols tancar la sessió?',
      'cancel': 'Cancel·lar',
      'updated': 'Perfil actualitzat.',
      'logged_out_title': 'Perfil de MobiliCat',
      'logged_out_sub':
          'Inicia sesió o crea un compte per accedir '
          'a totes les funcionalitats.',
      'login': 'Iniciar sessió',
      'register': 'Crear un compte',
      'retry': 'Tornar-hi',
      'error_load': 'No s’han pogut carregar les dades del perfil.',
    },
    'es': {
      'profile': 'Perfil',
      'edit_profile': 'Editar perfil',
      'preferences': 'Preferencias',
      'logout': 'Cerrar sesión',
      'bio': 'Bio',
      'birthday': 'Fecha de nacimiento',
      'email': 'Correo electrónico',
      'no_bio': 'Aún no has escrito nada sobre ti.',
      'no_birthday': 'Sin indicar',
      'logout_title': 'Cerrar sesión',
      'logout_confirm': '¿Seguro que quieres cerrar sesión?',
      'cancel': 'Cancelar',
      'updated': 'Perfil actualizado.',
      'logged_out_title': 'Perfil de MobiliCat',
      'logged_out_sub':
          'Inicia sesión o crea una cuenta para acceder '
          'a todas las funcionalidades.',
      'login': 'Iniciar sesión',
      'register': 'Crear una cuenta',
      'retry': 'Reintentar',
      'error_load': 'No se han podido cargar los datos del perfil.',
    },
    'en': {
      'profile': 'Profile',
      'edit_profile': 'Edit profile',
      'preferences': 'Settings',
      'logout': 'Log out',
      'bio': 'Bio',
      'birthday': 'Date of birth',
      'email': 'Email',
      'no_bio': 'You haven’t written anything about yourself yet.',
      'no_birthday': 'Not specified',
      'logout_title': 'Log out',
      'logout_confirm': 'Are you sure you want to log out?',
      'cancel': 'Cancel',
      'updated': 'Profile updated.',
      'logged_out_title': 'MobiliCat Profile',
      'logged_out_sub': 'Log in or create an account to access all features.',
      'login': 'Log in',
      'register': 'Create an account',
      'retry': 'Retry',
      'error_load': 'Failed to load profile data.',
    },
  };

  static String get(String langCode, String key) {
    return _translations[langCode]?[key] ?? _translations['ca']?[key] ?? key;
  }
}
