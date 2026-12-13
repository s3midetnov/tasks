// Настройки сайта. Меняй только этот файл.
// Пока supabaseUrl и supabaseAnonKey пустые, сайт работает в демо-режиме:
// данные хранятся только в твоём браузере, вход в админку — с любым паролем.

window.TASKS_CONFIG = {
  title: "Задачи",
  subtitle: "Общий список дел. Предлагай новые задачи и дополняй существующие — всё появится после проверки.",

  // Оба значения есть в Supabase: кнопка Connect вверху проекта или Settings → API Keys.
  supabaseUrl: "https://wxybhhcucdzqylbwkhhb.supabase.co",      // например "https://abcdefgh.supabase.co"
  supabaseAnonKey: "sb_publishable_8fveE1687Muy_WEx274oeA_whLIeewu"   // publishable key (sb_publishable_...) или старый anon key. НИКОГДА не secret / service_role!
};
