#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Roda `block` capturando NSException.
///
/// Frameworks C++/ObjC (AVFAudio à frente de todos) sinalizam erro de estado lançando
/// exceção ObjC — `required condition is false: ...`. O `try` do Swift não pega isso:
/// a exceção sobe até o runtime e o processo aborta (SIGABRT). Este wrapper é a única
/// forma de transformar esses casos em erro recuperável.
///
/// Devolve a exceção capturada, ou nil se o bloco rodou até o fim.
/// Use só para blindar chamadas de framework — não para controle de fluxo do app.
NSException *_Nullable BTCatchingObjCException(void(NS_NOESCAPE ^block)(void));

NS_ASSUME_NONNULL_END
