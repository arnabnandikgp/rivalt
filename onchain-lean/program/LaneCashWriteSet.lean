import LaneCashMetadata

namespace Program.LaneCashWriteSet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open Governance (Env)
open CollectPoolLocator (Layout Sized)
open LaneCashFinalState (Committed)
open BankWithdrawalTable (tailRows)
open BankWithdrawalLayout (zone)
open BankWithdrawalIndex (assigned ptr extent)
open BankTable (descriptor)
open LaneCashBank (outside)
open LaneCashSerial (fixedRows Input table Started)
open LaneCashGeometry (Sizes)
open LaneCashSerialInput (data)
open BankRegion (Only)
variable {s u z : SvmState} {ctx ip r m j : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {D : Layout} {plan : Plan} {req : Request} {out : Venue.Tick.Change} {pos : Ptr} {p len : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {i n used : Nat} {k : Key}
    {h : Input s p len xs keys} {y : Raw}

def writes (i : Nat) := i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 8 ∨ 9 ≤ i

def Excluded (p : Ptr) (xs : List SerializedAccSpec) (j : Ptr) :=
  ∀ i, i < xs.length → writes i → ¬inSpanNat (data p xs i) (descriptor xs i).dataLen.toNat j

theorem tail (h : Input s p len xs keys) (away : Excluded p xs j)
    (pos : 0 < (zone (table h) keys).size k) :
    ¬inSpanNat ((zone (table h) keys).ptr k) ((zone (table h) keys).size k) j := by
  obtain ⟨i,eq,lo,hi,_⟩ := assigned pos
  simp only [zone,ptr,extent,eq]
  exact away i hi (Or.inr (Or.inr (Or.inr (Or.inr lo))))

theorem noJournal (ok : LaneCashPlan.plan e a rows req = some plan) (sz : Sized D rows)
    (off : ∀ k, 0 < D.size k → ¬inSpanNat (D.ptr k) (D.size k) j) :
    outside D plan j := by
  unfold outside
  by_cases zero : plan.credit = 0
  · rw [(LaneCashEffects.unpaid ok zero).1];trivial
  obtain ⟨_,l,p,y,found,paid,_⟩ := LaneCashEffects.required ok (Nat.pos_of_ne_zero zero)
  obtain ⟨lenL,lenP⟩ := LaneCashPageJournal.sizes found
  obtain ⟨left,right⟩ := LaneCashRetained.present found
  have aL := (sz _ left).trans lenL
  have aP := (sz _ right).trans lenP
  have hl := off l.account.key (by omega)
  have hp := off p.account.key (by omega)
  unfold inSpanNat at hl hp
  rw [paid]
  dsimp only
  omega

theorem fixed (away : Excluded p xs j) (hi : i < xs.length) (write : writes i)
    (size : (BankTable.record s p xs i).data.length = n) :
    ¬inSpanNat (data p xs i) n j := by
  rw [BankTable.size] at size
  rw [← size]
  exact away i hi write

theorem only (init : Started s z p len ctx xs keys e used h)
    (shape : Sizes (fixedRows s p xs))
    (ok : LaneCashPlan.plan e (fixedRows s p xs) (tailRows s p xs) req = some plan)
    (committed : Committed (zone (table h) keys) z u ctx (accPtr p xs 3) (accPtr p xs 5)
      (accPtr p xs 4) (data p xs 8) (fixedRows s p xs) (tailRows s p xs) plan out) :
    Only s u p xs writes := by
  intro j high off
  have many := h.enough
  have level := init.frame.level
  rw [init.level] at level
  have away : Excluded p xs j := off
  have m := fixed (s:=s) (i:=3) away (by omega) (by unfold writes;decide) shape.shape.margin
  have ip := fixed (s:=s) (i:=5) away (by omega) (by unfold writes;decide) shape.shape.position
  have l := fixed (s:=s) (i:=4) away (by omega) (by unfold writes;decide) shape.lane
  have r := fixed (s:=s) (i:=8) away (by omega) (by unfold writes;decide) shape.shape.execution
  unfold inSpanNat data at m ip
  refine (committed.keep j (by rw [init.level];omega)
    ⟨by omega,by omega,by omega,r,noJournal ok init.bank.sz (fun _ => tail h away),?_⟩ l).trans
    (init.frame.keep j high)
  intro k mem
  have size := committed.pages k mem
  rw [← size]
  exact tail h away (by omega)

end Program.LaneCashWriteSet
