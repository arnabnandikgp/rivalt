import ProducerLayout

namespace Program.ProducerPosted
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}
open ProducerFront (Prepared)
open ProducerServices (Services balance)
open ProducerScope (Scope Away retained together later)
open ProducerApproval (gateApproval verify Approved)
variable (h : Services s p len xs env addr) (many : 9 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openMargin p len xs s = .ok mb t) (b : openReg p len xs t = .ok rb u)
open ProducerLayout (marginImage registrationImage)
variable (ok : late p len xs u = .ok () v) (saved : finish p xs mb rb v = .ok () post)

structure Posted (s t u post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  scope : Scope s post p xs
  marginHeader : BankFrame.same t post (margin p xs) 88
  regHeader : BankFrame.same u post (reg p xs) 88
  debit : funds post (payer p xs) = funds u (payer p xs)
  quiet : traceOf post = traceOf u
  logs : post.logs = s.logs

theorem apart (tab : Table s p xs len) (hi : i < xs.length) {q size : Ptr}
    (out : Outside (payer p xs) (accPtr p xs i) size q) :
    ¬inSpanNat (AccountView.dataPtr (accPtr p xs i)) size.toNat q := by
  have b := BankCreationCarry.slot tab hi
  have pos := b.data
  have own := b.owner
  have skip := out.2
  unfold inSpanNat at *
  omega

include h many a b front ok saved

theorem effect :
    ProducerWrites.Written v post (margin p xs) (reg p xs)
      (marginImage s p xs len mb) (registrationImage s p xs len rb) := by
  obtain ⟨w,step,result⟩ := ProducerLayout.finishable h many front a b ok
  rw [saved] at step
  cases step
  exact result

theorem posted : Posted s t u post p xs := by
  have tab := h.initial.tab
  have w := effect h many front a b ok saved
  have first := (h.first t mb a).1
  have second := (h.second t u mb rb a b).1
  have fr := (ProducerLate.spec h many front a b).frame _ ok
  have stable := later (ProducerLate.scope h a b) fr
  have level := ProducerLevel.save _ _ _ _ _ _ _ _ _ v () post saved
  have trace := w.quiet.trans fr.trace
  have logs : post.logs = s.logs := (congrArg (fun x => x.2.2.1) trace).trans
    (second.logs.trans first.logs)
  have d : 4 < xs.length := by omega
  have e : 5 < xs.length := by omega
  have m := BankCreationCarry.slot tab d
  have r := BankCreationCarry.slot tab e
  have dm := m.data
  have dr := r.data
  have mh := m.low
  have rh := r.low
  have sep := BankSetupSpace.boundary tab (by decide : 4 < 5) e (by decide : 1698 ≤ 10240)
  have debit := BankSetupSpace.pay tab (i := 1) (by omega)
  have cost := BankSetupSpace.before tab (by decide : 1 ≤ 4) d
  have lo := tab.below
  have top := first.stack
  have next := second.stack
  unfold GovernRoute.data at sep cost
  have same (q : Ptr) (hi : s.stackSp.toNat ≤ q.toNat)
      (nm : ¬inSpanNat (AccountView.dataPtr (accPtr p xs 4)) 1698 q)
      (nr : ¬inSpanNat (AccountView.dataPtr (accPtr p xs 5)) 215 q) :
      post.mem q = u.mem q :=
    (w.frame _ nm nr).trans (fr.keep q (by omega))
  refine ⟨⟨by rw [level];exact stable.stack,?_⟩,?_,?_,?_,trace,logs⟩
  · intro q hi away
    exact (w.frame q (apart tab d away.1) (apart tab e away.2)).trans (stable.keep q hi away)
  · unfold margin
    intro q ge lt
    have keep := same q (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
    apply keep.trans
    apply second.keep q (by omega)
    have own := r.owner
    have pay := BankSetupSpace.boundary tab (by decide : 1 < 4) d (by decide : 0 ≤ 10240)
    have payData := (BankCreationCarry.slot tab (i := 1) (by omega)).data
    have coin := BankSetupSpace.coin tab (i := 1) (by omega)
    unfold GovernRoute.data at pay
    unfold Outside payer reg inSpanNat
    constructor <;> omega
  · unfold reg
    intro q ge lt
    exact same q (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · have fit := (accPtr p xs 5).toNat_lt
    have stay : BankFrame.same u post (accPtr p xs 1+ABI.accLamportsOffset) 8 := by
      intro q ge lt
      exact same q (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
    simpa [funds,payer] using congrArg UInt64.toNat (BankFrame.word stay (by omega) 0 (by decide))

end Program.ProducerPosted
