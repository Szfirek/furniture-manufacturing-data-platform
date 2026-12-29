USE [FurnitureSourceDB];
GO


DECLARE @HistoryThrough date = NULL;

SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'FurnitureSourceDB'
    THROW 51100, 'Wrong database.', 1;

IF DATABASE_PRINCIPAL_ID(N'furniture_pipeline') IS NULL
    THROW 51101, 'Create the furniture_pipeline database user first.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    IF OBJECT_ID(N'dbo.SimulationDays', N'U') IS NULL
    BEGIN
        CREATE TABLE dbo.SimulationDays (
            BusinessDate date NOT NULL PRIMARY KEY,
            RunKind varchar(10) NOT NULL CHECK (RunKind IN ('BASELINE', 'DAILY')),
            RunId nvarchar(300) NULL,
            RecordedAtUtc datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
        );
    END;

    IF NOT EXISTS (SELECT 1 FROM dbo.SimulationDays WITH (UPDLOCK, HOLDLOCK))
    BEGIN
        IF @HistoryThrough IS NULL
            THROW 51102, 'Set @HistoryThrough to the last simulated day.', 1;

        IF EXISTS (
            SELECT 1 FROM dbo.Zamowienia
            WHERE CAST(DataZlozenia AS date) > @HistoryThrough
        )
            THROW 51103, 'There are orders after @HistoryThrough.', 1;

        INSERT INTO dbo.SimulationDays (BusinessDate, RunKind)
        VALUES (@HistoryThrough, 'BASELINE');
    END;

    GRANT SELECT, INSERT ON OBJECT::dbo.SimulationDays TO [furniture_pipeline];

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

SELECT TOP (10) BusinessDate, RunKind, RunId, RecordedAtUtc
FROM dbo.SimulationDays
ORDER BY BusinessDate DESC;
GO
