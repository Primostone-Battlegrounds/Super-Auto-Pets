import assert from 'node:assert/strict';

// Seed only the shelf in a separate simulator session. The delivered Lua still
// builds CoachViewState, handles the purchase and pager clicks, and draws the dock.
export function seedCoachFoodPager(session, { lua, lauxlib, to_luastring, to_jsstring }) {
  const [entry] = session.runtime.mountedScripts;
  const state = entry.env;
  const stackTop = lua.lua_gettop(state);
  const check = status => assert.equal(status, lua.LUA_OK,
    status === lua.LUA_OK ? undefined : to_jsstring(lua.lua_tostring(state, -1)));
  try {
    check(lauxlib.luaL_loadstring(state, to_luastring(`
      local app = ...
      local client = assert(app.raw)
      local session = assert(client.session)
      local shop = assert(session.run and session.run.shop or session.room.seats[session.seat].store)
      shop.foods = {}
      assert(shop:add_food_offer("apple", {cost = 10}))
      assert(shop:add_food_offer("honey", {cost = 10}))
      assert(shop:add_food_offer("apple"))
    `)));
    lua.lua_getglobal(state, to_luastring('OnStart'));
    for (let index = 1; ; index++) {
      const name = lua.lua_getupvalue(state, stackTop + 2, index);
      assert.ok(name, 'mounted OnStart must capture the pinned app');
      if (to_jsstring(name) === 'app') break;
      lua.lua_pop(state, 1);
    }
    lua.lua_remove(state, stackTop + 2);
    check(lua.lua_pcall(state, 1, 0, 0));
  } finally {
    lua.lua_settop(state, stackTop);
  }
}
