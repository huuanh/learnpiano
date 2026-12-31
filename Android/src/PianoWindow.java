package local.xiu.maypiano;

import android.app.Activity;
import android.content.res.Configuration;
import android.os.Build;
import android.view.*;

// Shared by the keyboard and the full score. Transient system bars should
// overlay the keys without changing the position of a note under a finger.
final class PianoWindow {
    static boolean landscape(Activity activity) {
        return activity.getResources().getConfiguration().orientation==Configuration.ORIENTATION_LANDSCAPE;
    }

    static void setup(Activity activity,Window window,View root) {
        if(Build.VERSION.SDK_INT>=30) {
            window.setDecorFitsSystemWindows(false);
            root.setOnApplyWindowInsetsListener((v,insets)->{
                int bars=immersive(activity)?WindowInsets.Type.captionBar():WindowInsets.Type.systemBars();
                android.graphics.Insets safe=insets.getInsets(bars|WindowInsets.Type.displayCutout());
                v.setPadding(safe.left,safe.top,safe.right,safe.bottom);
                return insets;
            });
        }
        refresh(activity,window);
    }

    private static boolean immersive(Activity activity) {
        return landscape(activity) && !activity.isInMultiWindowMode();
    }

    static void refresh(Activity activity,Window window) {
        View decor=window.getDecorView();
        boolean hide=immersive(activity);
        if(Build.VERSION.SDK_INT>=30) {
            WindowInsetsController controller=window.getInsetsController();
            int bars=WindowInsets.Type.statusBars()|WindowInsets.Type.navigationBars();
            if(hide) {
                controller.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
                controller.hide(bars);
            } else {
                controller.show(bars);
            }
            decor.requestApplyInsets();
        } else {
            decor.setSystemUiVisibility(hide?View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY|
                View.SYSTEM_UI_FLAG_FULLSCREEN|View.SYSTEM_UI_FLAG_HIDE_NAVIGATION:View.SYSTEM_UI_FLAG_VISIBLE);
        }
    }
}
