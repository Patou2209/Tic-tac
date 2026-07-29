import 'package:flutter/material.dart';

class AdModel {
  final String id;
  final String title;
  final double? price;
  final bool isNegotiable;
  final bool isFree;
  final String location;
  final String timeAgo;
  final String imageUrl;
  final String category;
  final bool isUrgent;
  final bool isTopAd;
  final bool isVerified;
  final bool isAvailableOnline;

  const AdModel({
    required this.id,
    required this.title,
    this.price,
    this.isNegotiable = false,
    this.isFree = false,
    required this.location,
    required this.timeAgo,
    required this.imageUrl,
    required this.category,
    this.isUrgent = false,
    this.isTopAd = false,
    this.isVerified = false,
    this.isAvailableOnline = false,
  });

  String get priceDisplay {
    if (isFree) return 'Gratuit';
    if (isNegotiable) return 'Négociable';
    if (price != null) return '${price!.toStringAsFixed(0)} FCFA';
    return 'Prix non indiqué';
  }
}

class CategoryModel {
  final String id;
  final String name;
  final IconData icon;
  final int count;
  final int colorValue;

  const CategoryModel({
    required this.id,
    required this.name,
    required this.icon,
    required this.count,
    required this.colorValue,
  });
}

// Sample data — all icons are native Material/Flutter IconData
final List<CategoryModel> sampleCategories = [
  const CategoryModel(id: 'auto',       name: 'Véhicules',       icon: Icons.directions_car,       count: 12450, colorValue: 0xFF1565C0),
  const CategoryModel(id: 'property',   name: 'Immobilier',      icon: Icons.home_work,             count: 8320,  colorValue: 0xFF6A1B9A),
  const CategoryModel(id: 'jobs',       name: 'Emploi',          icon: Icons.work_outline,          count: 5640,  colorValue: 0xFF00838F),
  const CategoryModel(id: 'electronics',name: 'Électronique',    icon: Icons.devices,               count: 9870,  colorValue: 0xFF1B5E20),
  const CategoryModel(id: 'home',       name: 'Maison & Jardin', icon: Icons.chair_outlined,        count: 7230,  colorValue: 0xFFE65100),
  const CategoryModel(id: 'fashion',    name: 'Mode',            icon: Icons.checkroom,             count: 11200, colorValue: 0xFFAD1457),
  const CategoryModel(id: 'pets',       name: 'Animaux',         icon: Icons.pets,                  count: 3450,  colorValue: 0xFF4E342E),
  const CategoryModel(id: 'sports',     name: 'Sports & Loisirs',icon: Icons.sports_soccer,         count: 4560,  colorValue: 0xFF558B2F),
  const CategoryModel(id: 'baby',       name: 'Bébé & Enfant',   icon: Icons.child_care,            count: 2890,  colorValue: 0xFF0277BD),
  const CategoryModel(id: 'services',   name: 'Services',        icon: Icons.handyman,              count: 6780,  colorValue: 0xFF37474F),
];

final List<AdModel> sampleFeaturedAds = [
  AdModel(
    id: '1',
    title: 'Toyota Corolla 2020 - Très bon état',
    price: 8500000,
    location: 'Abidjan, Cocody',
    timeAgo: 'il y a 2h',
    imageUrl: 'https://images.unsplash.com/photo-1549924231-f129b911e442?w=400&q=80',
    category: 'Véhicules',
    isTopAd: true,
    isVerified: true,
  ),
  AdModel(
    id: '2',
    title: 'iPhone 15 Pro Max 256GB - Neuf scellé',
    price: 750000,
    location: 'Abidjan, Plateau',
    timeAgo: 'il y a 5h',
    imageUrl: 'https://images.unsplash.com/photo-1695048133142-1a20484d2569?w=400&q=80',
    category: 'Électronique',
    isTopAd: true,
  ),
  AdModel(
    id: '3',
    title: 'Villa F5 avec piscine à vendre - Angré',
    price: 85000000,
    location: 'Abidjan, Angré',
    timeAgo: 'il y a 1j',
    imageUrl: 'https://images.unsplash.com/photo-1580587771525-78b9dba3b914?w=400&q=80',
    category: 'Immobilier',
    isTopAd: true,
    isVerified: true,
  ),
  AdModel(
    id: '4',
    title: 'Samsung Galaxy S24 Ultra - 512GB',
    price: 620000,
    location: 'Abidjan, Marcory',
    timeAgo: 'il y a 3h',
    imageUrl: 'https://images.unsplash.com/photo-1610945415295-d9bbf067e59c?w=400&q=80',
    category: 'Électronique',
  ),
];

final List<AdModel> sampleRecentAds = [
  AdModel(
    id: '5',
    title: 'Canapé 3 places en tissu - Excellent état',
    price: 120000,
    location: 'Abidjan, Yopougon',
    timeAgo: 'il y a 30min',
    imageUrl: 'https://images.unsplash.com/photo-1555041469-a586c61ea9bc?w=400&q=80',
    category: 'Maison & Jardin',
    isUrgent: true,
  ),
  AdModel(
    id: '6',
    title: 'Robe de soirée dorée - Taille 38',
    price: 35000,
    location: 'Abidjan, Riviera',
    timeAgo: 'il y a 1h',
    imageUrl: 'https://images.unsplash.com/photo-1595777457583-95e059d581b8?w=400&q=80',
    category: 'Mode',
  ),
  AdModel(
    id: '7',
    title: 'Chiot Labrador 2 mois - Vacciné',
    price: 150000,
    location: 'Abidjan, Cocody',
    timeAgo: 'il y a 2h',
    imageUrl: 'https://images.unsplash.com/photo-1586671267731-da2cf3ceeb80?w=400&q=80',
    category: 'Animaux',
    isVerified: true,
  ),
  AdModel(
    id: '8',
    title: 'Développeur Flutter senior - CDI',
    price: 800000,
    location: 'Abidjan, Plateau',
    timeAgo: 'il y a 4h',
    imageUrl: 'https://images.unsplash.com/photo-1498050108023-c5249f4df085?w=400&q=80',
    category: 'Emploi',
    isAvailableOnline: true,
  ),
  AdModel(
    id: '9',
    title: 'Vélo VTT Shimano 21 vitesses - Adulte',
    price: 85000,
    location: 'Bouaké, Centre',
    timeAgo: 'il y a 6h',
    imageUrl: 'https://images.unsplash.com/photo-1571068316344-75bc76f77890?w=400&q=80',
    category: 'Sports & Loisirs',
    isUrgent: true,
  ),
  AdModel(
    id: '10',
    title: 'MacBook Pro M3 14" - 512GB SSD',
    price: 1250000,
    location: 'Abidjan, Zone 4',
    timeAgo: 'il y a 8h',
    imageUrl: 'https://images.unsplash.com/photo-1517336714731-489689fd1ca8?w=400&q=80',
    category: 'Électronique',
    isTopAd: true,
    isVerified: true,
  ),
];
