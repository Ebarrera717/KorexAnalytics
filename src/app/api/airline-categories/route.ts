import { NextRequest, NextResponse } from 'next/server';
import { AirlineCategoryService } from '@/lib/airline-category-service';

export const dynamic = 'force-dynamic';

export async function GET(req: NextRequest) {
    try {
        const { searchParams } = new URL(req.url);
        const search = searchParams.get('search') || undefined;
        const airlineCode = searchParams.get('airlineCode') || undefined;
        const isActiveParam = searchParams.get('isActive');
        let isActive: boolean | undefined = undefined;
        if (isActiveParam === 'true' || isActiveParam === '1') isActive = true;
        else if (isActiveParam === 'false' || isActiveParam === '0') isActive = false;

        const categories = await AirlineCategoryService.getAllCategories(isActive, search, airlineCode);
        return NextResponse.json({ success: true, categories });
    } catch (err: any) {
        console.error('[API_AIRLINE_CATEGORIES_GET_ERROR]', err);
        return NextResponse.json(
            { success: false, message: err.message || 'Error al listar categorías por aerolínea.' },
            { status: 500 }
        );
    }
}

export async function POST(req: NextRequest) {
    try {
        const body = await req.json();
        const { id, airlineCode, airlineName, categoryName, classes, isActive } = body;

        if (!airlineCode || !String(airlineCode).trim()) {
            return NextResponse.json({ success: false, message: 'El código de la aerolínea es requerido.' }, { status: 400 });
        }
        if (!airlineName || !String(airlineName).trim()) {
            return NextResponse.json({ success: false, message: 'El nombre de la aerolínea es requerido.' }, { status: 400 });
        }
        if (!categoryName || !String(categoryName).trim()) {
            return NextResponse.json({ success: false, message: 'El nombre de la categoría es requerido.' }, { status: 400 });
        }
        if (!classes || !AirlineCategoryService.normalizeClasses(String(classes))) {
            return NextResponse.json({ success: false, message: 'Debe ingresar al menos una clase (ej: J, C, D).' }, { status: 400 });
        }

        const result = await AirlineCategoryService.saveCategory({
            id: id ? Number(id) : undefined,
            airlineCode: String(airlineCode),
            airlineName: String(airlineName),
            categoryName: String(categoryName),
            classes: String(classes),
            isActive: isActive !== undefined ? Boolean(isActive) : true
        });

        return NextResponse.json({ success: true, id: result.savedId });
    } catch (err: any) {
        console.error('[API_AIRLINE_CATEGORIES_POST_ERROR]', err);
        return NextResponse.json(
            { success: false, message: err.message || 'Error al guardar la categoría de aerolínea.' },
            { status: 500 }
        );
    }
}

export async function DELETE(req: NextRequest) {
    try {
        const { searchParams } = new URL(req.url);
        const id = Number(searchParams.get('id'));
        if (!id || Number.isNaN(id)) {
            return NextResponse.json({ success: false, message: 'El parámetro id es requerido.' }, { status: 400 });
        }

        await AirlineCategoryService.deleteCategory(id);
        return NextResponse.json({ success: true });
    } catch (err: any) {
        console.error('[API_AIRLINE_CATEGORIES_DELETE_ERROR]', err);
        return NextResponse.json(
            { success: false, message: err.message || 'Error al eliminar la categoría.' },
            { status: 500 }
        );
    }
}
