window.SAFEROUTE_GOOGLE_MAPS_API_KEY = 'YOUR_GOOGLE_MAPS_API_KEY';

(function loadGoogleMaps() {
  var key = window.SAFEROUTE_GOOGLE_MAPS_API_KEY || '';
  if (!key || key.indexOf('YOUR_') === 0) {
    console.warn('Missing Google Maps API key for web.');
    return;
  }

  var script = document.createElement('script');
  script.src = 'https://maps.googleapis.com/maps/api/js?key=' + encodeURIComponent(key);
  script.async = false;
  document.head.appendChild(script);
})();
