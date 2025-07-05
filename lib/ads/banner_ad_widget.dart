import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class BannerAdWidget extends StatefulWidget {
  const BannerAdWidget({super.key});

  @override
  State<BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends State<BannerAdWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();

    _bannerAd = BannerAd(
      adUnitId: 'ca-app-pub-7812860626853832/9209962912', // Your real Ad Unit ID here
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          setState(() {
            _isLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          debugPrint('Ad failed to load: $error');
        },
      ),
    );

    _bannerAd!.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = _bannerAd?.size.width.toDouble() ?? AdSize.banner.width.toDouble();
    final height = _bannerAd?.size.height.toDouble() ?? AdSize.banner.height.toDouble();

    return Container(
      alignment: Alignment.center,
      width: width,
      height: height,
      color: Colors.grey.shade200,
      child: _isLoaded && _bannerAd != null
          ? AdWidget(ad: _bannerAd!)
          : const Center(
        child: Text(
          'Loading Ad...',
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ),
    );
  }
}
