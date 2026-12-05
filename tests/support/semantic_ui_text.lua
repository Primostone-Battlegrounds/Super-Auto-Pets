return function(node)
    local text = node.text
    if type(text) == "string" then return text:match("^<b>(.*)</b>$") or text end
    return text
end
