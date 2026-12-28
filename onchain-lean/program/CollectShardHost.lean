import CollectShardCheck
import CollectDistribution

namespace Program.CollectShardHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput CollectTable CollectView CollectVisit Portfolio CollectShardCheck CollectCharge CollectDistribution

/-! Separate the reference credit into lookup, metadata, arithmetic
and the exact successful update. An empty debt visits no pool. -/
def funds (pool : Raw) (y : Collection) := Wire.read pool.data 48 16 + y.pool.toNat
def residue (pool : Raw) (y : Collection) := Wire.read pool.data 64 16 + y.dust.toNat

def Fits (pool : Raw) (y : Collection) (seq : Ptr) :=
  funds pool y < 2^128 ∧ residue pool y < 2^128 ∧ Transfer.next (word pool 80) = some seq

def updated (pool : Raw) (y : Collection) (seq : Ptr) : Bytes :=
  Wire.put pool.data 48 (encode 16 (funds pool y) ++ encode 16 (residue pool y) ++ encode 8 seq.toNat)

def stage (domain account : Key) (st : Cross.Stage) (keys : RiskWire.Keys) (x : Row)
    (y : Collection) (pool : Raw) (seq : Ptr) : Cross.Stage :=
  {st with
    used := keys.settlement :: keys.state :: keys.risk :: st.used
    remaining := st.remaining.map (fun a =>
      if a.account.key == keys.settlement then {a with data := updated pool y seq} else a)
    logs := st.logs ++ [Cross.collectionLog domain account x y seq (funds pool y) (residue pool y)]}

variable {e : Env} {domain account : Key} {st : Cross.Stage} {keys : RiskWire.Keys}
    {x : Row} {y : Collection} {pool : Raw} {seq : Ptr}

theorem free (empty : y.pool = 0) :
    Cross.credit e.runtime domain account st keys x y =
      some {st with used := keys.state :: keys.risk :: st.used} := by
  simp [Cross.credit,empty]

theorem paid (pos : 0 < y.pool) (out : Cross.Stage) :
    Cross.credit e.runtime domain account st keys x y = some out ↔
      ∃ pool seq, RiskWire.lookup st.remaining keys.settlement = some pool ∧
        Valid e pool domain x.market ∧ Fits pool y seq ∧
        stage domain account st keys x y pool seq = out := by
  simp [Cross.credit,show y.pool ≠ 0 by omega,guard,Option.bind_eq_some_iff,Valid,
    Fits,funds,residue,stage,updated,and_assoc]

theorem accepted (pos : 0 < y.pool) :
    (∃ out, Cross.credit e.runtime domain account st keys x y = some out) ↔
      ∃ pool seq, RiskWire.lookup st.remaining keys.settlement = some pool ∧
        Valid e pool domain x.market ∧ Fits pool y seq := by
  constructor
  · rintro ⟨out,ok⟩
    obtain ⟨a,b,c,d,f,_⟩ := (paid pos out).mp ok
    exact ⟨a,b,c,d,f⟩
  · rintro ⟨a,b,c,d,f⟩
    exact ⟨_,(paid pos _).mpr ⟨a,b,c,d,f,rfl⟩⟩

theorem compatible {s : SvmState} {acc : Ptr} {total prior : Nat}
    (im : Image (input s) acc pool) (len : pool.data.length = 88) :
    Fits pool (paymentAt total prior x) seq ↔
      CollectEffect.FitsCredit s (AccountView.dataPtr acc) (due x).toNat
        (surplus total prior (due x).toNat) seq := by
  have b : BytesAt s (AccountView.dataPtr acc) pool.data := ⟨im.bytes.fits,im.bytes.data⟩
  have a : WideMemory.value s (AccountView.dataPtr acc+48) = Wire.read pool.data 48 16 :=
    WideMemory.read b 48 (by omega)
  have d : WideMemory.value s (AccountView.dataPtr acc+64) = Wire.read pool.data 64 16 :=
    WideMemory.read b 64 (by omega)
  have c : s.readU64 (AccountView.dataPtr acc+80) = word pool 80 :=
    OwnerRead.wordAt b 80 (by omega)
  simp only [Fits,CollectEffect.FitsCredit,funds,residue,paymentAt,Int.toNat_natCast,a,d,c]

end Program.CollectShardHost
