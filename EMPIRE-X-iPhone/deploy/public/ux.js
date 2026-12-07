/* EMPIRE X — سلوكيات واجهة خفيفة: شفافية زر المحادثة أثناء التمرير. بلا منطق لعب. */
(function(){var t=0;function on(){document.body.classList.add("ux-scrolling");clearTimeout(t);t=setTimeout(function(){document.body.classList.remove("ux-scrolling")},700)}
document.addEventListener("scroll",function(e){if(e.target&&e.target.id==="main")on()},{capture:true,passive:true})})();
