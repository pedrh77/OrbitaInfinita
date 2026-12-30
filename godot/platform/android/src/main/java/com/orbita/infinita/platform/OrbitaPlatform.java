package com.orbita.infinita.platform;

import android.app.Activity;
import android.os.Handler;
import android.os.Looper;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.interstitial.InterstitialAd;
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Arrays;
import java.util.HashSet;
import java.util.Set;

public final class OrbitaPlatform extends GodotPlugin {
    private static final String LEGACY_URL = "file:///android_asset/index.html";
    private static final String PRODUCTION_PACKAGE = "com.orbita.infinita";
    private final Handler main = new Handler(Looper.getMainLooper());
    private ConsentInformation consent;
    private RewardedAd rewarded;
    private InterstitialAd interstitial;
    private boolean ready;
    private boolean initializing;
    private boolean loadingRewarded;
    private boolean loadingInterstitial;
    private boolean fullscreen;
    private WebView migrationView;

    public OrbitaPlatform(Godot godot) {
        super(godot);
    }

    @Override public String getPluginName() {
        return "OrbitaPlatform";
    }

    @Override public Set<SignalInfo> getPluginSignals() {
        return new HashSet<>(Arrays.asList(
            new SignalInfo("ad_result", String.class, Boolean.class, Boolean.class),
            new SignalInfo("privacy_required", Boolean.class),
            new SignalInfo("legacy_result", String.class, Boolean.class)
        ));
    }

    @UsedByGodot
    public void startAds() {
        main.post(() -> {
            Activity activity = getActivity();
            if (activity == null || consent != null) return;
            consent = UserMessagingPlatform.getConsentInformation(activity);
            consent.requestConsentInfoUpdate(activity, new ConsentRequestParameters.Builder().build(),
                () -> UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity, error -> updateConsent()),
                error -> updateConsent());
        });
    }

    private void updateConsent() {
        boolean required = consent.getPrivacyOptionsRequirementStatus()
            == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED;
        emitSignal("privacy_required", required);
        if (!consent.canRequestAds()) {
            rewarded = null;
            interstitial = null;
            return;
        }
        if (ready) {
            loadAds();
            return;
        }
        Activity activity = getActivity();
        if (activity == null || initializing) return;
        initializing = true;
        new Thread(() -> MobileAds.initialize(activity.getApplicationContext(), status -> main.post(() -> {
            initializing = false;
            ready = true;
            loadAds();
        })), "orbita-ads-init").start();
    }

    @UsedByGodot
    public void privacyOptions() {
        main.post(() -> {
            Activity activity = getActivity();
            if (activity == null || consent == null || fullscreen) return;
            UserMessagingPlatform.showPrivacyOptionsForm(activity, error -> updateConsent());
        });
    }

    private boolean mayShow() {
        Activity activity = getActivity();
        return ready && activity != null && !activity.isFinishing() && consent != null && consent.canRequestAds();
    }

    private void loadAds() {
        if (!mayShow()) return;
        Activity activity = getActivity();
        if (rewarded == null && !loadingRewarded) {
            loadingRewarded = true;
            RewardedAd.load(activity, activity.getString(R.string.orbita_rewarded_unit_id),
                new AdRequest.Builder().build(), new RewardedAdLoadCallback() {
                    @Override public void onAdLoaded(RewardedAd ad) {
                        loadingRewarded = false;
                        if (mayShow()) rewarded = ad;
                    }
                    @Override public void onAdFailedToLoad(LoadAdError error) {
                        loadingRewarded = false;
                    }
                });
        }
        if (interstitial == null && !loadingInterstitial) {
            loadingInterstitial = true;
            InterstitialAd.load(activity, activity.getString(R.string.orbita_interstitial_unit_id),
                new AdRequest.Builder().build(), new InterstitialAdLoadCallback() {
                    @Override public void onAdLoaded(InterstitialAd ad) {
                        loadingInterstitial = false;
                        if (mayShow()) interstitial = ad;
                    }
                    @Override public void onAdFailedToLoad(LoadAdError error) {
                        loadingInterstitial = false;
                    }
                });
        }
    }

    @UsedByGodot
    public void showAd(String request, boolean forReward) {
        main.post(() -> {
            if (!mayShow() || fullscreen || (forReward ? rewarded == null : interstitial == null)) {
                emitSignal("ad_result", request, false, false);
                loadAds();
                return;
            }
            fullscreen = true;
            boolean[] earned = {false};
            FullScreenContentCallback callback = new FullScreenContentCallback() {
                private boolean finished;

                private void finish(boolean shown) {
                    if (finished) return;
                    finished = true;
                    fullscreen = false;
                    emitSignal("ad_result", request, shown, shown && earned[0]);
                    loadAds();
                }

                @Override public void onAdDismissedFullScreenContent() { finish(true); }
                @Override public void onAdFailedToShowFullScreenContent(AdError error) { finish(false); }
            };
            if (forReward) {
                RewardedAd ad = rewarded;
                rewarded = null;
                ad.setFullScreenContentCallback(callback);
                ad.show(getActivity(), item -> earned[0] = true);
            } else {
                InterstitialAd ad = interstitial;
                interstitial = null;
                ad.setFullScreenContentCallback(callback);
                ad.show(getActivity());
            }
        });
    }

    @UsedByGodot
    public boolean needsLegacyRead() {
        Activity activity = getActivity();
        return activity != null && PRODUCTION_PACKAGE.equals(activity.getPackageName());
    }

    @UsedByGodot
    public void readLegacy() {
        main.post(() -> {
            Activity activity = getActivity();
            if (migrationView != null || activity == null || !needsLegacyRead()) {
                emitSignal("legacy_result", "", false);
                return;
            }
            WebView reader = new WebView(activity);
            migrationView = reader;
            reader.getSettings().setJavaScriptEnabled(true);
            reader.getSettings().setDomStorageEnabled(true);
            reader.getSettings().setAllowFileAccess(true);
            reader.getSettings().setAllowContentAccess(false);
            reader.getSettings().setBlockNetworkLoads(true);
            reader.setWebViewClient(new WebViewClient() {
                private boolean readStarted;

                @Override public void onPageFinished(WebView view, String url) {
                    if (readStarted || !LEGACY_URL.equals(url) || migrationView != reader) return;
                    readStarted = true;
                    reader.evaluateJavascript(
                        "(() => { try { return [localStorage.getItem('orbita-infinita-v1')," +
                        "localStorage.getItem('orbita-infinita-performance-v1')]; } catch (_) { return null; } })()",
                        result -> finishMigration(reader, result, result != null && !"null".equals(result)));
                }
            });
            reader.loadUrl(LEGACY_URL);
            main.postDelayed(() -> finishMigration(reader, "", false), 5000);
        });
    }

    private void finishMigration(WebView reader, String value, boolean ok) {
        if (migrationView != reader) return;
        migrationView = null;
        reader.destroy();
        emitSignal("legacy_result", value != null ? value : "", ok);
    }
}
