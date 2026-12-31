    // === BEGIN weread-fullscreen-patch ===
    (function () {
        var hideNativeScrollBars = function (cw) {
            try {
                if (cw && cw.viewport) {
                    if (cw.viewport.verticalScrollBar && typeof cw.viewport.verticalScrollBar.set === 'function') {
                        cw.viewport.verticalScrollBar.set('hidden');
                    }
                    if (cw.viewport.horizontalScrollBar && typeof cw.viewport.horizontalScrollBar.set === 'function') {
                        cw.viewport.horizontalScrollBar.set('hidden');
                    }
                }
            } catch (eSb1) {}
        };

        var buildWeReadCss = function (win) {
            var h = (win && win.outerHeight && win.outerHeight > 0)
                ? win.outerHeight
                : ((win && win.screen && win.screen.height) ? win.screen.height : 1448);

            return 'html{' +
                       'overflow:hidden !important;' +
                   '}' +
                   'body{' +
                       'overflow:visible !important;' +
                   '}' +
                   '::-webkit-scrollbar,html::-webkit-scrollbar,body::-webkit-scrollbar{' +
                       'display:none !important;' +
                       'width:0 !important;' +
                       'height:0 !important;' +
                       'background:transparent !important;' +
                   '}' +
                   '#readerPage,.readerPage,#shelfPage,.shelfPage{' +
                       'position:absolute !important;' +
                       'top:0 !important;' +
                       'left:0 !important;' +
                       'right:0 !important;' +
                       'height:' + h + 'px !important;' +
                       'bottom:auto !important;' +
                       'overflow:hidden !important;' +
                   '}' +
                   '#readerToolBar,.readerPage .readerToolBar,' +
                   '#shelfToolBar,.shelfPage .shelfContentContainer .shelfToolBar{' +
                       'position:absolute !important;' +
                       'top:auto !important;' +
                       'bottom:0 !important;' +
                       'padding-bottom:0 !important;' +
                       'height:26pt !important;' +
                       'line-height:26pt !important;' +
                   '}';
        };

        var armWeReadWindow = function (win) {
            try {
                if (!win || !win.location) { return; }
                var href = win.location.href || '';
                if (href.indexOf('weread.qq.com') === -1) { return; }

                var doc = win.document;
                if (doc && doc.head && !doc.getElementById('wr-fs-style')) {
                    var st = doc.createElement('style');
                    st.id = 'wr-fs-style';
                    st.type = 'text/css';
                    st.appendChild(doc.createTextNode(buildWeReadCss(win)));
                    doc.head.appendChild(st);
                }

                var enforceToolbars = function () {
                    try {
                        var d = win.document;
                        if (!d) { return; }
                        if (d.head && !d.getElementById('wr-fs-style')) {
                            var st2 = d.createElement('style');
                            st2.id = 'wr-fs-style';
                            st2.type = 'text/css';
                            st2.appendChild(d.createTextNode(buildWeReadCss(win)));
                            d.head.appendChild(st2);
                        }
                        var ids = ['readerToolBar', 'shelfToolBar'];
                        for (var i = 0; i < ids.length; i++) {
                            var el = d.getElementById(ids[i]);
                            if (el) {
                                if (el.className &&
                                    (el.className.indexOf('readerToolBar_Expand') !== -1 ||
                                     el.className.indexOf('shelfToolBar_Expand') !== -1)) {
                                    el.className = el.className
                                        .replace(/\breaderToolBar_Expand\b/g, '')
                                        .replace(/\bshelfToolBar_Expand\b/g, '');
                                }
                                if (el.style &&
                                    (el.style.paddingBottom !== '0px' ||
                                     el.style.position !== 'absolute' ||
                                     el.style.bottom !== '0px')) {
                                    el.style.cssText =
                                        'position:absolute !important;' +
                                        'top:auto !important;' +
                                        'bottom:0px !important;' +
                                        'padding-bottom:0px !important;' +
                                        'height:26pt !important;' +
                                        'line-height:26pt !important;';
                                }
                            }
                        }
                        if (win.pageYOffset && win.pageYOffset !== 0 && win.scrollTo) {
                            win.scrollTo(0, 0);
                        }
                    } catch (e1) {}
                };

                enforceToolbars();

                if (!win.__wrFsArmed) {
                    win.__wrFsArmed = true;
                    if (win.addEventListener) {
                        win.addEventListener('DOMContentLoaded', enforceToolbars, false);
                        win.addEventListener('load', function () {
                            enforceToolbars();
                            win.setTimeout(enforceToolbars, 50);
                            win.setTimeout(enforceToolbars, 250);
                            win.setTimeout(enforceToolbars, 800);
                        }, false);
                    }
                    // Fast check during initial chapter load (first 15s), then low-overhead guard.
                    var ticks = 0;
                    var fastTimer = win.setInterval(function () {
                        enforceToolbars();
                        ticks += 1;
                        if (ticks >= 60) {
                            win.clearInterval(fastTimer);
                            win.setInterval(enforceToolbars, 1000);
                        }
                    }, 250);
                }
            } catch (e) {}
        };

        if (b && b.cssInjector && b.cssInjector.styles && typeof b.cssInjector.styles.push === 'function') {
            b.cssInjector.styles.push(function (win) {
                var css = '';
                try {
                    hideNativeScrollBars(b.contentWindow && b.contentWindow.get ? b.contentWindow.get() : null);
                    var href = (win && win.location && win.location.href) ? win.location.href : '';
                    if (href.indexOf('weread.qq.com') !== -1) {
                        css = buildWeReadCss(win);
                        armWeReadWindow(win);
                    }
                } catch (e) {}
                return css;
            });
        }

        // Hook contentWindow navigation events AFTER browser.js initializes contentWindow.
        try {
            var hookContentWindow = function () {
                try {
                    if (!b.contentWindow || !b.contentWindow.get) { return; }
                    var cw = b.contentWindow.get();
                    if (!cw) { return; }
                    hideNativeScrollBars(cw);
                    if (cw.__wrFsCwHooked) { return; }
                    cw.__wrFsCwHooked = true;
                    var onNav = function () {
                        try {
                            hideNativeScrollBars(cw);
                            if (cw.window) {
                                armWeReadWindow(cw.window);
                            }
                        } catch (e2) {}
                    };
                    if (cw.addEventListener) {
                        cw.addEventListener('progress', onNav);
                        cw.addEventListener('documentLoad', onNav);
                        cw.addEventListener('visit', onNav);
                        cw.addEventListener('urlChange', onNav);
                    }
                } catch (e3) {}
            };
            setTimeout(hookContentWindow, 1000);
            setTimeout(hookContentWindow, 2500);
        } catch (e4) {}
    })();
    // === END weread-fullscreen-patch ===
