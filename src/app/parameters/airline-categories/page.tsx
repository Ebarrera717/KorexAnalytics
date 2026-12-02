'use client';

import React, { useState, useEffect, useMemo } from 'react';
import Link from 'next/link';
import {
    Plane,
    Plus,
    Search,
    Edit2,
    Trash2,
    CheckCircle2,
    AlertCircle,
    X,
    Save,
    Tag,
    ArrowLeft,
    RefreshCw,
    ToggleLeft,
    ToggleRight,
    Sparkles
} from 'lucide-react';
import { parseJsonResponse } from '@/lib/safe-json';

interface AirlineClassCategory {
    id: number;
    airlineCode: string;
    airlineName: string;
    categoryName: string;
    classes: string;
    isActive: boolean;
    createdAt?: string;
    updatedAt?: string;
}

interface AirlineLookupItem {
    code: string;
    name: string;
}

const SUGGESTED_CATEGORIES = [
    'Ejecutiva',
    'Económica',
    'Básica',
    'Premium Economy',
    'Primera Clase',
    'Flex',
    'Light'
];

function normalizeClassesClient(raw: string): string[] {
    if (!raw) return [];
    const tokens = raw
        .toUpperCase()
        .split(/[,;/\s]+/)
        .map(t => t.trim())
        .filter(Boolean);
    return Array.from(new Set(tokens));
}

export default function AirlineCategoriesPage() {
    const [categories, setCategories] = useState<AirlineClassCategory[]>([]);
    const [airlinesLookup, setAirlinesLookup] = useState<AirlineLookupItem[]>([]);
    const [loading, setLoading] = useState(true);
    const [search, setSearch] = useState('');
    const [statusFilter, setStatusFilter] = useState<'all' | 'active' | 'inactive'>('all');

    // Modal state
    const [showModal, setShowModal] = useState(false);
    const [modalMode, setModalMode] = useState<'create' | 'edit'>('create');
    const [saving, setSaving] = useState(false);
    const [errorMsg, setErrorMsg] = useState('');
    const [successMsg, setSuccessMsg] = useState('');

    // Form fields
    const [formId, setFormId] = useState<number | null>(null);
    const [formAirlineCode, setFormAirlineCode] = useState('');
    const [formAirlineName, setFormAirlineName] = useState('');
    const [formCategoryName, setFormCategoryName] = useState('');
    const [formClasses, setFormClasses] = useState('');
    const [formIsActive, setFormIsActive] = useState(true);
    const [airlineSearch, setAirlineSearch] = useState('');
    const [testClass, setTestClass] = useState('J');

    const fetchCategories = async () => {
        setLoading(true);
        try {
            const res = await fetch('/api/airline-categories');
            const data = await parseJsonResponse<any>(res, { categories: [] });
            if (data && Array.isArray(data.categories)) {
                setCategories(data.categories);
            }
        } catch (err) {
            console.error('Error al cargar categorías por aerolínea:', err);
        } finally {
            setLoading(false);
        }
    };

    const fetchAirlinesLookup = async () => {
        try {
            const res = await fetch('/api/executions/lookup?type=aerolineas');
            const data = await parseJsonResponse<any>(res, []);
            if (Array.isArray(data)) {
                setAirlinesLookup(data);
            }
        } catch (err) {
            console.warn('No se pudo cargar el catálogo de aerolíneas desde Zeus:', err);
        }
    };

    useEffect(() => {
        fetchCategories();
        fetchAirlinesLookup();
    }, []);

    const filteredCategories = useMemo(() => {
        const q = search.trim().toLowerCase();
        return categories.filter(c => {
            const matchesSearch =
                !q ||
                c.airlineCode.toLowerCase().includes(q) ||
                c.airlineName.toLowerCase().includes(q) ||
                c.categoryName.toLowerCase().includes(q) ||
                c.classes.toLowerCase().includes(q);

            if (statusFilter === 'active') return matchesSearch && c.isActive;
            if (statusFilter === 'inactive') return matchesSearch && !c.isActive;
            return matchesSearch;
        });
    }, [categories, search, statusFilter]);

    const filteredAirlinesDropdown = useMemo(() => {
        const q = airlineSearch.trim().toLowerCase();
        if (!q) return airlinesLookup.slice(0, 30);
        return airlinesLookup
            .filter(a => a.code.toLowerCase().includes(q) || a.name.toLowerCase().includes(q))
            .slice(0, 30);
    }, [airlinesLookup, airlineSearch]);

    const previewClasses = useMemo(() => normalizeClassesClient(formClasses), [formClasses]);

    const stats = useMemo(() => {
        const uniqueAirlines = new Set(categories.map(c => c.airlineCode.toUpperCase())).size;
        const uniqueCats = new Set(categories.map(c => c.categoryName.toUpperCase())).size;
        const activeCount = categories.filter(c => c.isActive).length;
        return { total: categories.length, uniqueAirlines, uniqueCats, activeCount };
    }, [categories]);

    const handleOpenCreate = () => {
        setModalMode('create');
        setFormId(null);
        setFormAirlineCode('');
        setFormAirlineName('');
        setFormCategoryName('');
        setFormClasses('');
        setFormIsActive(true);
        setAirlineSearch('');
        setTestClass('J');
        setErrorMsg('');
        setShowModal(true);
    };

    const handleOpenEdit = (item: AirlineClassCategory) => {
        setModalMode('edit');
        setFormId(item.id);
        setFormAirlineCode(item.airlineCode);
        setFormAirlineName(item.airlineName);
        setFormCategoryName(item.categoryName);
        setFormClasses(item.classes);
        setFormIsActive(item.isActive);
        setAirlineSearch('');
        setTestClass(normalizeClassesClient(item.classes)[0] || 'J');
        setErrorMsg('');
        setShowModal(true);
    };

    const handleSave = async (e: React.FormEvent) => {
        e.preventDefault();
        if (!formAirlineCode.trim()) {
            setErrorMsg('El código de la aerolínea es requerido (ej. AV, LA, AA).');
            return;
        }
        if (!formAirlineName.trim()) {
            setErrorMsg('El nombre de la aerolínea es requerido.');
            return;
        }
        if (!formCategoryName.trim()) {
            setErrorMsg('El nombre de la categoría es requerido (ej. Ejecutiva, Básica).');
            return;
        }
        if (previewClasses.length === 0) {
            setErrorMsg('Debe ingresar al menos una clase (ej. J, C, D).');
            return;
        }

        setSaving(true);
        setErrorMsg('');

        try {
            const res = await fetch('/api/airline-categories', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                    id: formId,
                    airlineCode: formAirlineCode.trim().toUpperCase(),
                    airlineName: formAirlineName.trim(),
                    categoryName: formCategoryName.trim(),
                    classes: previewClasses.join(','),
                    isActive: formIsActive
                })
            });

            const data = await parseJsonResponse<any>(res, { success: false });
            if (data && data.success) {
                setShowModal(false);
                setSuccessMsg(`Categoría "${formCategoryName}" para ${formAirlineName} (${formAirlineCode.toUpperCase()}) guardada correctamente.`);
                setTimeout(() => setSuccessMsg(''), 4500);
                await fetchCategories();
            } else {
                setErrorMsg(data?.message || 'Error al guardar la categoría.');
            }
        } catch (err: any) {
            setErrorMsg(err.message || 'Error al procesar la solicitud.');
        } finally {
            setSaving(false);
        }
    };

    const handleToggleActive = async (item: AirlineClassCategory) => {
        try {
            const res = await fetch('/api/airline-categories', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                    id: item.id,
                    airlineCode: item.airlineCode,
                    airlineName: item.airlineName,
                    categoryName: item.categoryName,
                    classes: item.classes,
                    isActive: !item.isActive
                })
            });
            const data = await parseJsonResponse<any>(res, { success: false });
            if (data && data.success) {
                await fetchCategories();
            }
        } catch (err) {
            console.error('Error al cambiar estado:', err);
        }
    };

    const handleDelete = async (item: AirlineClassCategory) => {
        if (!confirm(`¿Deseas eliminar la categoría "${item.categoryName}" de ${item.airlineName} (${item.airlineCode})?`)) {
            return;
        }
        try {
            const res = await fetch(`/api/airline-categories?id=${item.id}`, { method: 'DELETE' });
            const data = await parseJsonResponse<any>(res, { success: false });
            if (data && data.success) {
                setSuccessMsg(`Categoría "${item.categoryName}" eliminada.`);
                setTimeout(() => setSuccessMsg(''), 3500);
                await fetchCategories();
            }
        } catch (err) {
            console.error('Error al eliminar categoría:', err);
        }
    };

    const simulatedMatch = useMemo(() => {
        const cleanTest = testClass.trim().toUpperCase();
        if (!cleanTest) return false;
        return previewClasses.includes(cleanTest);
    }, [testClass, previewClasses]);

    return (
        <div className="p-6 md:p-8 space-y-6 max-w-6xl mx-auto w-full">
            {/* Header */}
            <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 border-b border-slate-800/80 pb-5">
                <div>
                    <div className="flex items-center gap-2 mb-1.5">
                        <Link
                            href="/parameters"
                            className="text-xs font-bold text-slate-400 hover:text-cyan-400 flex items-center gap-1 transition-colors"
                        >
                            <ArrowLeft className="w-3.5 h-3.5" />
                            <span>Volver a Parámetros</span>
                        </Link>
                    </div>
                    <h1 className="text-2xl font-extrabold text-white tracking-tight flex items-center gap-2.5">
                        <Tag className="w-6 h-6 text-teal-400" />
                        <span>Categorías de Clases por Aerolínea</span>
                    </h1>
                    <p className="text-xs text-slate-400 mt-0.5">
                        Configura qué clases corresponden a cada categoría por aerolínea (ej. Avianca J = Ejecutiva, LATAM J = Básica) para clasificar y filtrar tiquetes.
                    </p>
                </div>

                <div className="flex items-center gap-2">
                    <button
                        onClick={fetchCategories}
                        className="px-3.5 py-2.5 bg-slate-800 hover:bg-slate-700 text-slate-200 border border-slate-700 rounded-xl text-xs font-bold flex items-center gap-1.5 transition-all"
                    >
                        <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
                        <span>Recargar</span>
                    </button>
                    <button
                        onClick={handleOpenCreate}
                        className="px-4 py-2.5 bg-teal-500 hover:bg-teal-400 text-slate-950 rounded-xl text-xs font-extrabold flex items-center gap-1.5 transition-all shadow-lg shadow-teal-500/20"
                    >
                        <Plus className="w-4 h-4" />
                        <span>Nueva Categoría</span>
                    </button>
                </div>
            </div>

            {successMsg && (
                <div className="p-4 rounded-2xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-300 flex items-center gap-2.5 text-xs font-bold">
                    <CheckCircle2 className="w-4 h-4 shrink-0" />
                    <span>{successMsg}</span>
                </div>
            )}

            {/* KPIs */}
            <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
                <div className="bg-slate-800/70 border border-slate-700/70 rounded-2xl p-4">
                    <p className="text-[11px] font-bold text-slate-400 uppercase tracking-wider">Reglas Totales</p>
                    <p className="text-2xl font-extrabold text-white mt-1">{stats.total}</p>
                </div>
                <div className="bg-slate-800/70 border border-slate-700/70 rounded-2xl p-4">
                    <p className="text-[11px] font-bold text-slate-400 uppercase tracking-wider">Aerolíneas</p>
                    <p className="text-2xl font-extrabold text-cyan-400 mt-1">{stats.uniqueAirlines}</p>
                </div>
                <div className="bg-slate-800/70 border border-slate-700/70 rounded-2xl p-4">
                    <p className="text-[11px] font-bold text-slate-400 uppercase tracking-wider">Categorías Únicas</p>
                    <p className="text-2xl font-extrabold text-teal-400 mt-1">{stats.uniqueCats}</p>
                </div>
                <div className="bg-slate-800/70 border border-slate-700/70 rounded-2xl p-4">
                    <p className="text-[11px] font-bold text-slate-400 uppercase tracking-wider">Reglas Activas</p>
                    <p className="text-2xl font-extrabold text-emerald-400 mt-1">{stats.activeCount}</p>
                </div>
            </div>

            {/* Filtros de tabla */}
            <div className="flex flex-col sm:flex-row gap-3 items-stretch sm:items-center justify-between bg-slate-800/60 border border-slate-700/70 p-3.5 rounded-2xl">
                <div className="relative flex-1">
                    <Search className="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2" />
                    <input
                        type="text"
                        value={search}
                        onChange={e => setSearch(e.target.value)}
                        placeholder="Buscar por aerolínea (AV, LA), nombre, categoría (Ejecutiva) o clase (J)..."
                        className="w-full bg-slate-900 border border-slate-700 rounded-xl pl-10 pr-4 py-2 text-xs text-slate-100 placeholder:text-slate-500 focus:border-teal-500 focus:outline-none"
                    />
                </div>
                <div className="flex items-center gap-1.5 bg-slate-900 p-1 rounded-xl border border-slate-700/80">
                    {(['all', 'active', 'inactive'] as const).map(st => (
                        <button
                            key={st}
                            onClick={() => setStatusFilter(st)}
                            className={`px-3 py-1.5 rounded-lg text-xs font-bold transition-all ${
                                statusFilter === st
                                    ? 'bg-teal-500 text-slate-950'
                                    : 'text-slate-400 hover:text-white'
                            }`}
                        >
                            {st === 'all' ? 'Todas' : st === 'active' ? 'Activas' : 'Inactivas'}
                        </button>
                    ))}
                </div>
            </div>

            {/* Tabla */}
            <div className="bg-slate-800/70 border border-slate-700/80 rounded-2xl overflow-hidden shadow-sm">
                {loading ? (
                    <div className="p-12 text-center text-slate-400 text-xs font-medium">
                        Cargando categorías configuradas...
                    </div>
                ) : filteredCategories.length === 0 ? (
                    <div className="p-12 text-center space-y-3">
                        <Plane className="w-10 h-10 text-slate-600 mx-auto" />
                        <p className="text-sm font-bold text-slate-300">No hay categorías configuradas aún</p>
                        <p className="text-xs text-slate-400 max-w-md mx-auto">
                            Crea tu primera regla indicando la aerolínea (ej. <strong className="text-cyan-400">AV</strong> - Avianca), la categoría (ej. <strong className="text-teal-400">Ejecutiva</strong>) y las clases (ej. <strong className="text-white">J, C, D</strong>).
                        </p>
                        <button
                            onClick={handleOpenCreate}
                            className="inline-flex items-center gap-1.5 px-4 py-2 bg-teal-500 hover:bg-teal-400 text-slate-950 rounded-xl text-xs font-extrabold transition-all"
                        >
                            <Plus className="w-4 h-4" />
                            <span>Crear Primera Categoría</span>
                        </button>
                    </div>
                ) : (
                    <div className="overflow-x-auto">
                        <table className="w-full text-left border-collapse">
                            <thead>
                                <tr className="bg-slate-900/90 border-b border-slate-700/80 text-[11px] font-extrabold text-slate-400 uppercase tracking-wider">
                                    <th className="py-3.5 px-4">Aerolínea</th>
                                    <th className="py-3.5 px-4">Categoría</th>
                                    <th className="py-3.5 px-4">Clases Asociadas</th>
                                    <th className="py-3.5 px-4 text-center">Estado</th>
                                    <th className="py-3.5 px-4 text-right">Acciones</th>
                                </tr>
                            </thead>
                            <tbody className="divide-y divide-slate-700/60 text-xs">
                                {filteredCategories.map(item => {
                                    const classChips = normalizeClassesClient(item.classes);
                                    return (
                                        <tr key={item.id} className="hover:bg-slate-700/30 transition-colors">
                                            <td className="py-3.5 px-4">
                                                <div className="flex items-center gap-2.5">
                                                    <span className="px-2.5 py-1 rounded-lg bg-cyan-500/15 border border-cyan-500/30 text-cyan-300 font-mono font-extrabold text-xs">
                                                        {item.airlineCode}
                                                    </span>
                                                    <span className="font-bold text-slate-100">{item.airlineName}</span>
                                                </div>
                                            </td>
                                            <td className="py-3.5 px-4">
                                                <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-teal-500/15 border border-teal-500/30 text-teal-300 font-extrabold text-xs">
                                                    <Tag className="w-3 h-3" />
                                                    {item.categoryName}
                                                </span>
                                            </td>
                                            <td className="py-3.5 px-4">
                                                <div className="flex flex-wrap gap-1.5">
                                                    {classChips.map(cls => (
                                                        <span
                                                            key={cls}
                                                            className="px-2 py-0.5 rounded-md bg-slate-900 border border-slate-600 text-slate-100 font-mono font-bold text-[11px]"
                                                        >
                                                            {cls}
                                                        </span>
                                                    ))}
                                                </div>
                                            </td>
                                            <td className="py-3.5 px-4 text-center">
                                                <button
                                                    onClick={() => handleToggleActive(item)}
                                                    className={`inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-[11px] font-bold transition-all ${
                                                        item.isActive
                                                            ? 'bg-emerald-500/15 text-emerald-300 border border-emerald-500/30 hover:bg-emerald-500/25'
                                                            : 'bg-slate-700/60 text-slate-400 border border-slate-600 hover:text-slate-200'
                                                    }`}
                                                    title="Cambiar estado"
                                                >
                                                    {item.isActive ? (
                                                        <>
                                                            <ToggleRight className="w-4 h-4" />
                                                            <span>Activa</span>
                                                        </>
                                                    ) : (
                                                        <>
                                                            <ToggleLeft className="w-4 h-4" />
                                                            <span>Inactiva</span>
                                                        </>
                                                    )}
                                                </button>
                                            </td>
                                            <td className="py-3.5 px-4 text-right">
                                                <div className="inline-flex items-center gap-1.5">
                                                    <button
                                                        onClick={() => handleOpenEdit(item)}
                                                        className="p-2 rounded-lg bg-slate-700/70 hover:bg-cyan-500/20 text-slate-300 hover:text-cyan-300 transition-colors"
                                                        title="Editar"
                                                    >
                                                        <Edit2 className="w-3.5 h-3.5" />
                                                    </button>
                                                    <button
                                                        onClick={() => handleDelete(item)}
                                                        className="p-2 rounded-lg bg-slate-700/70 hover:bg-rose-500/20 text-slate-300 hover:text-rose-400 transition-colors"
                                                        title="Eliminar"
                                                    >
                                                        <Trash2 className="w-3.5 h-3.5" />
                                                    </button>
                                                </div>
                                            </td>
                                        </tr>
                                    );
                                })}
                            </tbody>
                        </table>
                    </div>
                )}
            </div>

            {/* Modal Crear / Editar */}
            {showModal && (
                <div className="fixed inset-0 z-50 bg-slate-950/80 backdrop-blur-sm flex items-center justify-center p-4">
                    <div className="bg-slate-900 border border-slate-700 rounded-2xl w-full max-w-xl shadow-2xl overflow-hidden">
                        <div className="px-6 py-4 bg-slate-800/80 border-b border-slate-700 flex items-center justify-between">
                            <div className="flex items-center gap-2.5">
                                <div className="p-2 rounded-xl bg-teal-500/15 text-teal-400">
                                    <Tag className="w-4 h-4" />
                                </div>
                                <div>
                                    <h2 className="text-sm font-extrabold text-white">
                                        {modalMode === 'create' ? 'Nueva Categoría de Aerolínea' : 'Editar Categoría de Aerolínea'}
                                    </h2>
                                    <p className="text-[11px] text-slate-400">
                                        Asocia las clases tarifarias que corresponden a esta categoría.
                                    </p>
                                </div>
                            </div>
                            <button
                                onClick={() => setShowModal(false)}
                                className="p-1.5 rounded-lg text-slate-400 hover:text-white hover:bg-slate-700"
                            >
                                <X className="w-4 h-4" />
                            </button>
                        </div>

                        <form onSubmit={handleSave} className="p-6 space-y-4 text-xs">
                            {errorMsg && (
                                <div className="p-3 rounded-xl bg-rose-500/10 border border-rose-500/30 text-rose-300 flex items-center gap-2 font-bold">
                                    <AlertCircle className="w-4 h-4 shrink-0" />
                                    <span>{errorMsg}</span>
                                </div>
                            )}

                            {/* Selector rápido desde catálogo Zeus */}
                            {airlinesLookup.length > 0 && (
                                <div className="bg-slate-800/60 border border-slate-700/80 rounded-xl p-3 space-y-2">
                                    <label className="block text-[11px] font-bold text-cyan-400 uppercase tracking-wider">
                                        Selección Rápida de Aerolínea (Catálogo Zeus)
                                    </label>
                                    <input
                                        type="text"
                                        value={airlineSearch}
                                        onChange={e => setAirlineSearch(e.target.value)}
                                        placeholder="Filtrar aerolínea (ej. AV, Avianca, LA, LATAM)..."
                                        className="w-full bg-slate-900 border border-slate-700 rounded-lg px-3 py-1.5 text-xs text-slate-100 focus:border-cyan-500 focus:outline-none"
                                    />
                                    <div className="flex flex-wrap gap-1.5 max-h-24 overflow-y-auto pt-1">
                                        {filteredAirlinesDropdown.map(a => (
                                            <button
                                                type="button"
                                                key={`${a.code}-${a.name}`}
                                                onClick={() => {
                                                    setFormAirlineCode(a.code.toUpperCase());
                                                    setFormAirlineName(a.name);
                                                }}
                                                className={`px-2 py-1 rounded-lg border text-[11px] font-bold transition-all ${
                                                    formAirlineCode.toUpperCase() === a.code.toUpperCase()
                                                        ? 'bg-cyan-500 text-slate-950 border-cyan-400'
                                                        : 'bg-slate-900 text-slate-300 border-slate-700 hover:border-cyan-500/60'
                                                }`}
                                            >
                                                <span className="font-mono">{a.code}</span> · {a.name.substring(0, 22)}
                                            </button>
                                        ))}
                                    </div>
                                </div>
                            )}

                            <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                                <div>
                                    <label className="block text-slate-300 font-bold mb-1">Código Aerolínea *</label>
                                    <input
                                        type="text"
                                        value={formAirlineCode}
                                        onChange={e => setFormAirlineCode(e.target.value.toUpperCase())}
                                        placeholder="Ej: AV, LA, 134"
                                        className="w-full bg-slate-950 border border-slate-700 rounded-xl px-3 py-2 text-slate-100 font-mono uppercase focus:border-teal-500 focus:outline-none"
                                        required
                                    />
                                </div>
                                <div className="sm:col-span-2">
                                    <label className="block text-slate-300 font-bold mb-1">Nombre Aerolínea *</label>
                                    <input
                                        type="text"
                                        value={formAirlineName}
                                        onChange={e => setFormAirlineName(e.target.value)}
                                        placeholder="Ej: Avianca, LATAM Airlines"
                                        className="w-full bg-slate-950 border border-slate-700 rounded-xl px-3 py-2 text-slate-100 focus:border-teal-500 focus:outline-none"
                                        required
                                    />
                                </div>
                            </div>

                            <div>
                                <label className="block text-slate-300 font-bold mb-1">Categoría *</label>
                                <input
                                    type="text"
                                    value={formCategoryName}
                                    onChange={e => setFormCategoryName(e.target.value)}
                                    placeholder="Ej: Ejecutiva, Básica, Económica"
                                    className="w-full bg-slate-950 border border-slate-700 rounded-xl px-3 py-2 text-slate-100 focus:border-teal-500 focus:outline-none"
                                    required
                                />
                                <div className="flex flex-wrap gap-1.5 mt-2">
                                    {SUGGESTED_CATEGORIES.map(cat => (
                                        <button
                                            type="button"
                                            key={cat}
                                            onClick={() => setFormCategoryName(cat)}
                                            className={`px-2.5 py-1 rounded-full text-[11px] font-bold border transition-all ${
                                                formCategoryName.toLowerCase() === cat.toLowerCase()
                                                    ? 'bg-teal-500 text-slate-950 border-teal-400'
                                                    : 'bg-slate-800 text-slate-300 border-slate-700 hover:border-teal-500/60'
                                            }`}
                                        >
                                            {cat}
                                        </button>
                                    ))}
                                </div>
                            </div>

                            <div>
                                <label className="block text-slate-300 font-bold mb-1">
                                    Clases de esta Categoría (separadas por coma) *
                                </label>
                                <input
                                    type="text"
                                    value={formClasses}
                                    onChange={e => setFormClasses(e.target.value.toUpperCase())}
                                    placeholder="Ej: J, C, D, Z"
                                    className="w-full bg-slate-950 border border-slate-700 rounded-xl px-3 py-2 text-slate-100 font-mono uppercase focus:border-teal-500 focus:outline-none"
                                    required
                                />
                                {previewClasses.length > 0 && (
                                    <div className="flex flex-wrap gap-1.5 mt-2">
                                        {previewClasses.map(cls => (
                                            <span
                                                key={cls}
                                                className="px-2 py-0.5 rounded-md bg-teal-500/15 border border-teal-500/30 text-teal-300 font-mono font-bold text-[11px]"
                                            >
                                                {cls}
                                            </span>
                                        ))}
                                    </div>
                                )}
                            </div>

                            {/* Simulador rápido */}
                            <div className="bg-slate-800/60 border border-slate-700/80 rounded-xl p-3 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                                <div className="flex items-center gap-2">
                                    <Sparkles className="w-4 h-4 text-amber-400 shrink-0" />
                                    <span className="text-[11px] font-bold text-slate-300">Probar clase:</span>
                                    <input
                                        type="text"
                                        value={testClass}
                                        onChange={e => setTestClass(e.target.value.toUpperCase())}
                                        maxLength={4}
                                        className="w-16 bg-slate-950 border border-slate-700 rounded-lg px-2 py-1 text-center font-mono font-bold text-white uppercase focus:border-amber-400 focus:outline-none"
                                    />
                                </div>
                                <div className="text-[11px] font-bold">
                                    {simulatedMatch ? (
                                        <span className="text-emerald-400">
                                            ✓ Encaja en {formCategoryName || 'esta categoría'} ({formAirlineCode || 'Aerolínea'})
                                        </span>
                                    ) : (
                                        <span className="text-slate-400">
                                            No pertenece a esta regla
                                        </span>
                                    )}
                                </div>
                            </div>

                            <div className="flex items-center justify-between pt-2">
                                <label className="inline-flex items-center gap-2 cursor-pointer">
                                    <input
                                        type="checkbox"
                                        checked={formIsActive}
                                        onChange={e => setFormIsActive(e.target.checked)}
                                        className="rounded border-slate-600 bg-slate-900 text-teal-500 focus:ring-teal-500"
                                    />
                                    <span className="font-bold text-slate-300">Regla Activa</span>
                                </label>

                                <div className="flex items-center gap-2">
                                    <button
                                        type="button"
                                        onClick={() => setShowModal(false)}
                                        className="px-4 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-300 font-bold"
                                    >
                                        Cancelar
                                    </button>
                                    <button
                                        type="submit"
                                        disabled={saving}
                                        className="px-4 py-2 rounded-xl bg-teal-500 hover:bg-teal-400 disabled:opacity-50 text-slate-950 font-extrabold flex items-center gap-1.5"
                                    >
                                        <Save className="w-3.5 h-3.5" />
                                        <span>{saving ? 'Guardando...' : 'Guardar Categoría'}</span>
                                    </button>
                                </div>
                            </div>
                        </form>
                    </div>
                </div>
            )}
        </div>
    );
}
