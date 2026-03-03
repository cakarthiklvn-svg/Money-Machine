import sqlite3

conn = sqlite3.connect(r'D:\Money Machine AI\Market Data_1000 Stocks 10years\market_data.db')
c = conn.cursor()

# List all tables
c.execute("SELECT name FROM sqlite_master WHERE type='table'")
tables = c.fetchall()
print("Tables:", tables)

for t in tables:
    tname = t[0]
    print(f"\n=== Table: {tname} ===")
    c.execute(f"PRAGMA table_info('{tname}')")
    cols = c.fetchall()
    print("Columns:", cols)
    c.execute(f"SELECT COUNT(*) FROM '{tname}'")
    print("Row count:", c.fetchone()[0])
    c.execute(f"SELECT * FROM '{tname}' LIMIT 3")
    print("Sample rows:", c.fetchall())

# Check distinct symbols
for t in tables:
    tname = t[0]
    try:
        c.execute(f"SELECT DISTINCT symbol FROM '{tname}' LIMIT 10")
        print(f"\nDistinct symbols in {tname}:", c.fetchall())
    except:
        pass

# Check date range
for t in tables:
    tname = t[0]
    try:
        c.execute(f"SELECT MIN(date), MAX(date) FROM '{tname}'")
        print(f"\nDate range in {tname}:", c.fetchone())
    except:
        pass

conn.close()
