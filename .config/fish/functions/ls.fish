function ls --wraps='eza -al --color=always --group-directories-first --icons=always'
    eza -al --color=always --group-directories-first --icons=always $argv
end
