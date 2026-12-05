// CI/build fixture only; production font configuration remains unchanged.
module.exports = new Proxy({}, {
  get() {
    return '@font-face {font-family:"Inter";src:local("Arial");font-style:normal;font-weight:100 900;font-display:swap;}'
  },
})
