import CancelIsolatedQuiet

namespace Program.CancelIsolatedRefused
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (dataPtr keyPtr)
open GovernInput (Frame after)
open CancelGateResult (Ready)
open CancelGateInput (slots rows)
open CancelIsolatedBank (load search target Service Valid Hit)
open CancelIsolatedIndex (Original cursor count rest)
open CancelIsolatedRead (Header Identity Orders)
open CollectSequence (bind refused)
variable {s t u : SvmState} {p len height i code a m r l pid : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool} {used : Nat} {ma rec listing ip : Raw}

/-- Even a failed search through duplicate markers or an address
service failure leaves the attempted event and CPI trace unchanged. -/
theorem quiet (bad : load p len xs t = .err code u) : traceOf u = traceOf t := by
  have eq : observed (load p len xs t) = traceOf t :=
    CancelIsolatedQuiet.quiet _ _ _ _ _ _ t
  rw [bad] at eq
  exact eq

theorem wrongOrders (h : CancelIsolatedCheck.Input s a m r l pid e ma ip rec listing)
    (good : Header ip e.runtime.clearing) (same : Identity ip ma.account.key listing)
    (derived : PlacementAddresses.isolated pid m (dataPtr a) (keyPtr a) s = .ok () t)
    (wrong : ¬Orders ip rec) :
    CancelIsolated.check a m (dataPtr r) (dataPtr l) pid s = .err 6023 t := by
  have head := (CancelIsolatedRead.header h.position h.program).mpr ⟨good,rfl,rfl⟩
  have pos := h.position.image
  have size : ip.data.length = 157 := good.2.1.2.1
  have link := CancelIsolatedRead.identity h.margin.bytes.data pos.bytes size h.market.bytes h.marketSize
  rw [ite_eq_left same] at link
  have fr := (PlacementPositionFind.checked h.room pos.info.address).frame _ derived
  rw [CancelIsolated.check,bind head,bind link,bind derived,
    CancelIsolatedRead.orders (MakerHeader.later pos fr).bytes size (after h.record fr).bytes
      h.recordSize,ite_eq_right wrong]

variable (h : CancelGateRaw.Runtime s p xs len e) (ready : Ready s p xs len height e packed)
    (fr : Frame s t used)
include h ready fr

theorem missing (orig : Original xs)
    (no : RiskWire.lookup (rest s p xs) (target s p xs) = none) :
    load p len xs t = .err 6023 t := by
  have sel := CancelIsolatedIndex.lookup h.bank fr ready.1.1 (CancelIsolatedBank.keyAt h ready fr) orig
  rw [no] at sel
  change search p xs t = .err 6023 t at sel
  change (search p xs >>= fun j => do
    let acc ← Input.skipAccounts (accPtr p xs 7) j
    CancelIsolated.check acc (keyPtr (accPtr p xs 4)) (dataPtr (accPtr p xs 5))
      (dataPtr (accPtr p xs 2)) (OwnerPair.program p xs len)
    pure j) t = _
  rw [refused sel]

theorem stop (found : search p xs t = .ok i t)
    (bad : CancelIsolatedBank.check p len xs i t = .err code u) :
    load p len xs t = .err code u := by
  have hit := (CancelIsolatedBank.found h ready fr found).1
  change (search p xs >>= fun j => do
    let acc ← Input.skipAccounts (accPtr p xs 7) j
    CancelIsolated.check acc (keyPtr (accPtr p xs 4)) (dataPtr (accPtr p xs 5))
      (dataPtr (accPtr p xs 2)) (OwnerPair.program p xs len)
    pure j) t = _
  rw [bind found,bind (CancelIsolatedBank.skip h fr hit)]
  change (CancelIsolatedBank.check p len xs i >>= fun _ => pure i) t = _
  rw [refused bad]

variable (room : 112 ≤ t.stackSp.toNat)
include room

theorem invalidHeader (found : search p xs t = .ok i t)
    (bad : ¬Header (CancelIsolatedBank.position s p xs i) e.runtime.clearing) :
    load p len xs t =
      .err (if (CancelIsolatedBank.position s p xs i).account.writable then 6004 else 6028) t := by
  have input := CancelIsolatedBank.input h ready fr room (CancelIsolatedBank.found h ready fr found).1
  apply stop h ready fr found
  rw [CancelIsolatedBank.check,CancelIsolated.check,
    refused (CancelIsolatedRead.denied input.position input.program bad)]

theorem mismatch (found : search p xs t = .ok i t)
    (good : Header (CancelIsolatedBank.position s p xs i) e.runtime.clearing)
    (bad : ¬Identity (CancelIsolatedBank.position s p xs i)
      (rows s p xs).ma.account.key (rows s p xs).market) :
    load p len xs t = .err 6023 t := by
  have input := CancelIsolatedBank.input h ready fr room (CancelIsolatedBank.found h ready fr found).1
  have head := (CancelIsolatedRead.header input.position input.program).mpr ⟨good,rfl,rfl⟩
  have link := CancelIsolatedRead.identity input.margin.bytes.data input.position.image.bytes
    good.2.1.2.1 input.market.bytes input.marketSize
  rw [ite_eq_right bad] at link
  apply stop h ready fr found
  rw [CancelIsolatedBank.check,CancelIsolated.check,bind head,refused link]

theorem denied (svc : Service s t p len xs e)
    (no : ∀ i, Hit s p xs i → ¬Valid s p xs e i) :
    ∃ code u, load p len xs t = .err code u ∧ traceOf u = traceOf t := by
  cases op : load p len xs t with
  | err code u => exact ⟨code,u,rfl,quiet op⟩
  | ok i u =>
    obtain ⟨_,hit,valid,_⟩ := CancelIsolatedBank.loaded h ready fr room svc op
    exact (no _ hit valid).elim

end Program.CancelIsolatedRefused
