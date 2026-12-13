use mlua::prelude::*;
fn main() -> LuaResult<()> {
    let path = std::env::args().nth(1).expect("script");
    let lua = Lua::new();
    let src = std::fs::read_to_string(&path).unwrap();
    lua.globals().set("readfile", lua.create_function(|_, p: String| Ok(std::fs::read_to_string(p).unwrap_or_default()))?)?;
    lua.globals().set("loadsource", lua.create_function(|lua, (code, name): (String, String)| {
        lua.load(&code).set_name(name).into_function()
    })?)?;
    lua.load(&src).set_name(path).exec()
}
