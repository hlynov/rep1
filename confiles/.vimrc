" === Отображение ===
set number              " номера строк
set relativenumber      " относительные номера (удобно для 5j, 12k)
set cursorline          " подсветка текущей строки
set showcmd             " показывать незавершённые команды
set showmatch           " подсвечивать парные скобки
set ruler               " позиция курсора внизу
set laststatus=2        " всегда показывать статус-бар
set wildmenu            " автодополнение команд по Tab
set scrolloff=8         " не давать курсору упираться в край
set signcolumn=yes      " колонка для значков (git, линтеры)

" === Отступы (для Python/Go/JS — 4 пробела) ===
set expandtab           " Tab → пробелы
set tabstop=4           " ширина Tab
set shiftwidth=4        " ширина автоотступа
set softtabstop=4
set autoindent          " сохранять отступ при новой строке
set smartindent

" === Поиск ===
set incsearch           " подсвечивать по мере ввода
set hlsearch            " подсвечивать все совпадения
set ignorecase          " игнорировать регистр...
set smartcase           " ...но не игнорировать, если есть заглавные

" === Поведение ===
set encoding=utf-8
set mouse=a             " мышь (удобно в SSH-терминале)
set clipboard=unnamedplus " системный буфер обмена (если vim с +clipboard)
set backspace=indent,eol,start
set hidden              " можно переключаться с несохранённого буфера
set noswapfile          " без .swp-файлов (на сервере удобнее)
set nobackup
set nowritebackup

" === История и время ===
set history=1000
set undofile            " persistent undo — отмена работает между сессиями
set undodir=~/.vim/undo//
set updatetime=300      " быстрее реакция на события

" === Производительность ===
set lazyredraw
set ttyfast