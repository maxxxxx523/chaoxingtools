'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require('playwright-core');

const BROWSER_PATH = process.env.XUEXITONG_BROWSER_PATH || '';
const PROFILE_DIR = process.env.XUEXITONG_PROFILE_DIR || path.join(__dirname, '.browser-profile');
const LOGIN_URL = process.env.XUEXITONG_LOGIN_URL || 'https://passport2.chaoxing.com/login?fid=&refer=https%3A%2F%2Fi.chaoxing.com';
const COURSE_URL = (process.env.XUEXITONG_COURSE_URL || '').trim();
const START_URL = (process.env.XUEXITONG_START_URL || COURSE_URL || LOGIN_URL).trim();
const ACCOUNT = process.env.XUEXITONG_ACCOUNT || '';
const PASSWORD = process.env.XUEXITONG_PASSWORD || '';
const SCRIPT_PATH = process.env.XUEXITONG_SCRIPT_PATH || path.join(__dirname, 'v3_optimized.js');
const LOG_PATH = process.env.XUEXITONG_LOG_PATH || path.join(__dirname, 'launcher.log');
const PID_PATH = process.env.XUEXITONG_PID_PATH || path.join(__dirname, 'runner.pid');
const HEADLESS = process.env.XUEXITONG_HEADLESS === '1';
const SMOKE_TIMEOUT_MS = Number(process.env.XUEXITONG_SMOKE_MS || 0);
const POLL_INTERVAL_MS = 1500;

let stopping = false;
let scriptSource = '';
let coursePageReached = false;
const pageStates = new WeakMap();

function ensureParentDirectory(filePath) {
    fs.mkdirSync(path.dirname(filePath), { recursive: true });
}

function log(message) {
    ensureParentDirectory(LOG_PATH);
    const line = `[${new Date().toISOString()}] ${String(message)}`;
    fs.appendFileSync(LOG_PATH, `${line}\n`, 'utf8');
    if (!process.env.XUEXITONG_SILENT) {
        process.stdout.write(`${line}\n`);
    }
}

function alreadyRunning(pidPath) {
    try {
        const pid = Number.parseInt(fs.readFileSync(pidPath, 'utf8').trim(), 10);
        if (!Number.isInteger(pid) || pid <= 0 || pid === process.pid) {
            return false;
        }
        process.kill(pid, 0);
        return true;
    } catch (error) {
        return Boolean(error && error.code === 'EPERM');
    }
}

function writePidFile() {
    ensureParentDirectory(PID_PATH);
    fs.writeFileSync(PID_PATH, String(process.pid), 'utf8');
}

function removePidFile() {
    try {
        const pid = Number.parseInt(fs.readFileSync(PID_PATH, 'utf8').trim(), 10);
        if (pid === process.pid) {
            fs.unlinkSync(PID_PATH);
        }
    } catch {
        // The file may already be gone.
    }
}

function normalizeUrl(value) {
    if (!value) return '';
    if (value.startsWith('data:')) return value;
    try {
        const url = new URL(value);
        url.hash = '';
        return url.toString().replace(/\/$/, '');
    } catch {
        return value;
    }
}

function shouldNavigateToCourse(currentUrl, desiredUrl, pageReached, navigationAttempted) {
    return Boolean(desiredUrl &&
        currentUrl !== desiredUrl &&
        !pageReached &&
        !navigationAttempted);
}

function isLearningHost(hostname) {
    return /(^|\.)(chaoxing|chaoxingc|edu-?cloud|zhihuishu|xuexitong)\.com$/i.test(hostname) ||
        /(^|\.)chaoxing\.com\.cn$/i.test(hostname);
}

function isLoginPage(urlValue) {
    try {
        const url = new URL(urlValue);
        return /(^|\.)passport\d*\.chaoxing\.com$/i.test(url.hostname) ||
            (/\/login(?:\/|$)|passport/i.test(url.pathname) && isLearningHost(url.hostname));
    } catch {
        return false;
    }
}

function canContainLearningLogin(urlValue) {
    try {
        return isLearningHost(new URL(urlValue).hostname);
    } catch {
        return false;
    }
}

async function inspectLoginForm(page) {
    return page.evaluate(() => {
        const isVisible = (element) => {
            if (!element || !(element instanceof Element)) return false;
            const style = getComputedStyle(element);
            const rect = element.getBoundingClientRect();
            return style.display !== 'none' &&
                style.visibility !== 'hidden' &&
                Number(style.opacity || 1) !== 0 &&
                rect.width > 2 &&
                rect.height > 2;
        };
        const password = [...document.querySelectorAll('input[type="password"]')].some(isVisible);
        const loginText = [...document.querySelectorAll('button, input[type="submit"], a, span, div')]
            .some((element) => isVisible(element) &&
                /^(登录|立即登录|密码登录|账号密码登录|登 录)$/.test(
                    String(element.innerText || element.value || '').replace(/\s+/g, ' ').trim()
                ));
        return password || loginText;
    });
}

function loginPageHandler({ account, passwordValue }) {
        const now = Date.now();
        const isVisible = (element) => {
            if (!element || !(element instanceof Element)) return false;
            const style = getComputedStyle(element);
            const rect = element.getBoundingClientRect();
            return style.display !== 'none' &&
                style.visibility !== 'hidden' &&
                Number(style.opacity || 1) !== 0 &&
                rect.width > 2 &&
                rect.height > 2;
        };
        const textOf = (element) => String(
            element?.innerText ||
            element?.value ||
            element?.getAttribute?.('aria-label') ||
            ''
        ).replace(/\s+/g, ' ').trim();
        const pick = (selectors) => {
            for (const selector of selectors) {
                for (const element of document.querySelectorAll(selector)) {
                    if (isVisible(element) && !element.disabled) return element;
                }
            }
            return null;
        };
        const setValue = (element, value) => {
            if (!element || element.value === value) return;
            const prototype = element instanceof HTMLTextAreaElement
                ? HTMLTextAreaElement.prototype
                : HTMLInputElement.prototype;
            const setter = Object.getOwnPropertyDescriptor(prototype, 'value')?.set;
            if (setter) {
                setter.call(element, value);
            } else {
                element.value = value;
            }
            element.dispatchEvent(new Event('input', { bubbles: true }));
            element.dispatchEvent(new Event('change', { bubbles: true }));
        };

        const passwordTab = [...document.querySelectorAll('a, button, div, span')]
            .find((element) => isVisible(element) &&
                /^(密码登录|账号密码登录|使用密码登录)$/.test(textOf(element)));
        const passwordInput = pick([
            '#pwd',
            'input[name="pwd"]',
            'input[name="password"]',
            'input[type="password"]'
        ]);

        if (!passwordInput) {
            if (passwordTab) {
                passwordTab.click();
                return { state: 'switching-login-method' };
            }
            return { state: 'not-login-form' };
        }

        const captcha = pick([
            'input[name*="captcha"]',
            'input[id*="captcha"]',
            'img[src*="captcha"]',
            'img[id*="captcha"]'
        ]);
        if (captcha) {
            return { state: 'captcha-required' };
        }

        if (!account || !passwordValue) {
            return { state: 'credentials-missing' };
        }

        if (window.__xuexitongAutoLoginLastAttempt &&
            now - window.__xuexitongAutoLoginLastAttempt < 5000) {
            return { state: 'waiting-after-submit' };
        }

        const accountInput = pick([
            '#phone',
            'input[name="phone"]',
            'input[name="uname"]',
            '#uname',
            'input[name="userName"]',
            'input[name="username"]',
            'input[name="loginId"]',
            'input[type="tel"]',
            'input[placeholder*="手机"]',
            'input[placeholder*="账号"]',
            'input[placeholder*="用户"]'
        ]);
        if (!accountInput) {
            return { state: 'account-field-missing' };
        }

        setValue(accountInput, account);
        setValue(passwordInput, passwordValue);

        const exactLoginButtons = [...document.querySelectorAll('button, input[type="submit"], a, div')]
            .filter((element) => isVisible(element) &&
                /^(登录|立即登录|登 录)$/.test(textOf(element)));
        const loginButton = pick([
            '#loginBtn',
            'button[type="submit"]',
            'input[type="submit"]',
            '.login-btn',
            '[class*="login"] button'
        ]) || exactLoginButtons[0];

        window.__xuexitongAutoLoginLastAttempt = now;
        if (loginButton) {
            loginButton.click();
            return { state: 'submitted' };
        }

        const form = passwordInput.closest('form');
        if (form && typeof form.requestSubmit === 'function') {
            form.requestSubmit();
            return { state: 'form-submitted' };
        }

        return { state: 'login-button-missing' };
}

async function submitLoginIfPossible(page) {
    return page.evaluate(loginPageHandler, {
        account: ACCOUNT,
        passwordValue: PASSWORD,
    });
}

function getPageState(page) {
    let state = pageStates.get(page);
    if (!state) {
        state = {
            courseNavigationAttempted: false,
            lastLoginState: '',
            injectedUrl: '',
            reportedManualLogin: false,
        };
        pageStates.set(page, state);
    }
    return state;
}

async function processPage(page) {
    if (page.isClosed()) return;

    const url = page.url();
    const state = getPageState(page);
    let looksLikeLogin = isLoginPage(url);
    if (!looksLikeLogin && canContainLearningLogin(url)) {
        try {
            looksLikeLogin = await inspectLoginForm(page);
        } catch {
            return;
        }
    }

    if (looksLikeLogin) {
        if (!ACCOUNT || !PASSWORD) {
            if (!state.reportedManualLogin) {
                state.reportedManualLogin = true;
                log('Credentials are not configured; complete the login manually once in the opened browser.');
            }
            return;
        }

        try {
            const result = await submitLoginIfPossible(page);
            if (result?.state && result.state !== state.lastLoginState &&
                !['waiting-after-submit', 'not-login-form'].includes(result.state)) {
                state.lastLoginState = result.state;
                log(`Login page: ${result.state}`);
            }
        } catch (error) {
            log(`Login form interaction paused: ${error.message.split('\n')[0]}`);
        }
        return;
    }

    const currentUrl = normalizeUrl(url);
    const desiredUrl = normalizeUrl(COURSE_URL);

    let probe;
    try {
        probe = await page.evaluate(() => ({
            ready: Boolean(document.querySelector('#coursetree')),
            injected: Boolean(window.__xuexitongPlayerV3 && window.__xuexitongPlayerV3.configs),
            title: document.title,
        }));
    } catch {
        return;
    }

    if (probe?.ready || (desiredUrl && currentUrl === desiredUrl)) {
        coursePageReached = true;
    }

    if (shouldNavigateToCourse(
        currentUrl,
        desiredUrl,
        coursePageReached,
        state.courseNavigationAttempted
    )) {
        state.courseNavigationAttempted = true;
        log(`Login page cleared; opening course: ${COURSE_URL}`);
        try {
            await page.goto(COURSE_URL, { waitUntil: 'domcontentloaded', timeout: 30000 });
        } catch (error) {
            log(`Course page navigation will retry after the page settles: ${error.message.split('\n')[0]}`);
            state.courseNavigationAttempted = false;
        }
        return;
    }

    if (probe?.ready && !probe?.injected && state.injectedUrl !== currentUrl) {
        log(`Course page detected; injecting v3 script: ${probe.title || url}`);
        await page.evaluate(scriptSource);
        state.injectedUrl = currentUrl;
        log('v3 script injected.');
    }
}

function attachPage(context, page, pages) {
    if (pages.has(page)) return;
    pages.add(page);
    getPageState(page);

    page.on('console', (message) => {
        if (message.type() === 'warning' || message.type() === 'error') {
            log(`[page] ${message.text()}`);
        }
    });
    page.on('pageerror', (error) => log(`[page] ${error.message}`));
    page.on('close', () => pages.delete(page));

    page.on('framenavigated', (frame) => {
        if (frame === page.mainFrame()) {
            log(`Page navigated: ${frame.url()}`);
        }
    });
}

async function run() {
    if (!BROWSER_PATH) {
        throw new Error('Browser path was not provided by the launcher.');
    }

    log(`Launching ${HEADLESS ? 'headless ' : ''}browser with the saved profile.`);
    const context = await chromium.launchPersistentContext(PROFILE_DIR, {
        executablePath: BROWSER_PATH,
        headless: HEADLESS,
        viewport: null,
        acceptDownloads: false,
        args: [
            '--start-maximized',
            '--no-first-run',
            '--no-default-browser-check',
            '--disable-features=msEdgeFirstRunExperience',
        ],
    });
    if (SMOKE_TIMEOUT_MS > 0) {
        setTimeout(() => {
            log('Smoke-test timeout reached; closing the test browser.');
            stopping = true;
        }, SMOKE_TIMEOUT_MS);
    }

    const pages = new Set(context.pages());
    let initialPage = context.pages()[0] || await context.newPage();
    for (const page of pages) {
        attachPage(context, page, pages);
    }
    context.on('page', (page) => attachPage(context, page, pages));
    context.on('close', () => {
        stopping = true;
        log('Browser window closed.');
    });

    initialPage.setDefaultTimeout(5000);
    initialPage.setDefaultNavigationTimeout(30000);
    log(`Browser started. Opening: ${START_URL}`);
    try {
        if (initialPage.url() !== START_URL) {
            await initialPage.goto(START_URL, { waitUntil: 'domcontentloaded', timeout: 30000 });
        }
        log(`Initial page loaded: ${await initialPage.title()} (${initialPage.url()})`);
    } catch (error) {
        log(`Initial page is still loading: ${error.message.split('\n')[0]}`);
    }

    while (!stopping) {
        for (const page of [...pages]) {
            if (page.isClosed()) {
                pages.delete(page);
                continue;
            }
            try {
                await processPage(page);
            } catch (error) {
                log(`Page automation error (${page.url()}): ${error.message.split('\n')[0]}`);
            }
        }
        await delay(POLL_INTERVAL_MS);
    }

    try {
        await context.close();
    } catch {
        // The browser may already be closed.
    }
}

function delay(milliseconds) {
    return new Promise((resolve) => setTimeout(resolve, milliseconds));
}

function shutdown(signal) {
    if (stopping) return;
    stopping = true;
    log(`Runner stopped (${signal}).`);
}

async function main() {
    if (alreadyRunning(PID_PATH)) {
        log('Another automation runner is already active.');
        return;
    }

    writePidFile();
    scriptSource = fs.readFileSync(SCRIPT_PATH, 'utf8');
    log(`Runner started for profile: ${PROFILE_DIR}`);

    process.on('SIGINT', () => shutdown('SIGINT'));
    process.on('SIGTERM', () => shutdown('SIGTERM'));
    process.on('exit', removePidFile);

    await run();
}

process.on('uncaughtException', (error) => {
    log(`Unhandled error: ${error.stack || error.message}`);
    removePidFile();
    process.exit(1);
});

process.on('unhandledRejection', (error) => {
    log(`Unhandled promise rejection: ${error?.stack || error}`);
    removePidFile();
    process.exit(1);
});

if (require.main === module) {
    main()
        .catch((error) => {
            log(`Runner failed: ${error.stack || error.message}`);
            removePidFile();
            process.exitCode = 1;
        })
        .finally(removePidFile);
}

module.exports = {
    isLoginPage,
    loginPageHandler,
    normalizeUrl,
    shouldNavigateToCourse,
};

