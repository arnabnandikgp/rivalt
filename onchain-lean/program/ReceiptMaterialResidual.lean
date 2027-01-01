import ReceiptMaterialView
import ReceiptFinalFields

namespace Program.ReceiptMaterialResidual
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptMaterialData (Data Width)
open GovernInput (Frame)
open GovernCheck (Spec combine asSpec)

open ReceiptMaterialView (access fields accessed Views)
open ReceiptFinalHistorical (atoms)
open CollectSequence (bind)
open SweepFeesEligible (readByte load requireStep)
open LaneEndFind (answer search)

def query (s : SvmState) (q : Slots) :=
  answer (s.stackSp-128+88) (search s (dataPtr q.ma) q.pid)

abbrev resultKey (rt : Runtime) (b : Bundle) :=
  (rt.find (residualSeeds b)).map Prod.fst

abbrev Service (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) :=
  trader b → atoms b.ip 149 = 0 → b.extra = true → query s q = resultKey rt b

def account (q : Slots) := ReceiptMaterialAccounts.residual (dataPtr q.ma) q.res q.pid

theorem parts (q : Slots) : account q = (do
    let key ← LaneEndFind.find (dataPtr q.ma) q.pid
    requireKeyEq (keyPtr q.res) key 6002
    access q : SolanaM Unit) := by
  simp only [account,ReceiptMaterialAccounts.residual,ReceiptMaterialAccounts.find,
    LaneEndFind.find,access,ReceiptMaterialView.fields,GovernRole.assoc,CreateInvoke.pureBind]

theorem checked (im : Data s q msg b) (w : Width b) (v : Views s q rt b)
    (ex : b.extra = true) (service : query s q = resultKey rt b) (room : 128 ≤ s.stackSp.toNat) :
    Spec s (account q s) 128 (resultKey rt b = some b.res.raw.account.key ∧ balance rt b) := by
  rw [parts,←service]
  cases key : query s q with
  | none =>
    obtain ⟨c,t,fail,_⟩ := LaneEndFind.denied key
    simp only [Bind.bind,SolanaM.bind,fail]
    constructor
    · simp [GovernProof.Success]
    · intro _ h;cases h
  | some k =>
    obtain ⟨t,step,fr,atKey⟩ := LaneEndFind.accepted room key
    rw [bind step]
    have matched : readPubkey t (keyPtr q.res) = readPubkey t (s.stackSp-128+88) ↔
        b.res.raw.account.key = k :=
      AccountImage.keyEq ((im.later fr).res ex).key.bytes.data atKey
    have check (u : SvmState) :
        (requireKeyEq (keyPtr q.res) (s.stackSp-128+88) 6002 >>= fun _ => access q) t = .ok () u ↔
          (some k = some b.res.raw.account.key ∧ balance rt b) ∧ u = t := by
      have row : access q t = .ok () u ↔ balance rt b ∧ u = t :=
        accessed (im.later fr) w (GovernInput.keyAfter v.pid fr) ex (v.view ex 128 t fr)
      simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,matched,Option.some.injEq]
      constructor
      · rintro ⟨_,⟨eq,rfl⟩,ok⟩
        exact ⟨⟨eq.symm,(row.mp ok).1⟩,(row.mp ok).2⟩
      · rintro ⟨⟨eq,ok⟩,e⟩
        exact ⟨_,⟨eq.symm,rfl⟩,row.mpr ⟨ok,e⟩⟩
    constructor
    · simp [GovernProof.Success,check]
    · intro u ok;obtain rfl := (check _ |>.mp ok).2;exact fr

abbrev spent (b : Bundle) := if trader b then 128 else 0

def run (q : Slots) :=
  ReceiptMaterialAccounts.tail (dataPtr q.ma) (dataPtr q.ip) q.res q.pid q.count

theorem eight (eq : q.count = UInt64.ofNat b.size) : q.count = 8 ↔ b.extra = false := by
  rw [eq];cases ex : b.extra <;> simp [Bundle.size,ex]

theorem resultSpec (im : Data s q msg b) (w : Width b) (v : Views s q rt b)
    (service : Service s q rt b) (room : 128 ≤ s.stackSp.toNat) :
    Spec s (run q s) (spent b) (tail rt b) := by
  have kind : s.mem (dataPtr q.ma+79) = byte b.ma.raw 79 :=
    AccountImage.asByte im.ma.bytes 79 (by have := w.ma;omega)
  have zero : (s.readU64 (dataPtr q.ip+149) = 0) ↔ atoms b.ip 149 = 0 := by
    rw [← UInt64.toNat_inj,UInt64.toNat_zero]
    have eq : (s.readU64 (dataPtr q.ip+149)).toNat = atoms b.ip 149 :=
      read64 im.ip.bytes 149 (by have := w.ip;omega)
    rw [eq]
  simp only [run,ReceiptMaterialAccounts.tail,readByte,kind,beq_iff_eq,spent,tail,trader]
  by_cases tr : byte b.ma.raw 79 = 0
  · rw [ite_eq_left tr,ite_eq_left tr,ite_eq_left tr,load]
    have test (t : SvmState) : (do
        SolanaM.require (s.readU64 (dataPtr q.ip+149) == 0) 6006
        SolanaM.require (q.count == 9) 6002
        account q : SolanaM Unit) s = .ok () t ↔
        atoms b.ip 149 = 0 ∧ b.extra = true ∧ account q s = .ok () t := by
      simp only [requireStep,beq_iff_eq,zero,ReceiptMaterialInput.nine im.count]
    constructor
    · constructor
      · rintro ⟨t,op⟩
        obtain ⟨z,ex,ok⟩ := (test t).mp op
        exact ⟨z,ex,(checked im w v ex (service tr z ex) room).iff.mp ⟨t,ok⟩⟩
      · rintro ⟨z,ex,key,balance⟩
        obtain ⟨t,ok⟩ := (checked im w v ex (service tr z ex) room).iff.mpr ⟨key,balance⟩
        exact ⟨t,(test t).mpr ⟨z,ex,ok⟩⟩
    · intro t op
      obtain ⟨z,ex,ok⟩ := (test t).mp op
      exact (checked im w v ex (service tr z ex) room).frame _ ok
  · rw [ite_eq_right tr,ite_eq_right tr,ite_eq_right tr]
    exact asSpec fun _ => by rw [require_ok_iff,beq_iff_eq,eight im.count]

end Program.ReceiptMaterialResidual
