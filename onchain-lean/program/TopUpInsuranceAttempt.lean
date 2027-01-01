import TopUpInsuranceSigned

namespace Program.TopUpInsuranceAttempt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (slots resolve identify move)
open TopUpInsuranceAlias (many bundleRows splitSlots)
open TopUpInsuranceToken (Stack)
open TopUpInsuranceAddress (Service)
open TopUpInsuranceEffect (Written)
open MarketReservesInput (Reference)
open BankWire (message)
open GovernProof (Success)
variable {ev : Bytes}
open TopUpInsuranceSigned (Bank ids applied prepared)
open TopUpInsuranceMove (Ready test)
open TopUpInsuranceToken (issue Return Arrives)
open TopUpInsuranceWire (Slots check)
open TopUpInsuranceEffect (tail)
open TopUpInsuranceCredit (provisional)
open CashPacket (invoke Staged)
open TopUpInsuranceInput (views)
open CollectSequence (bind)
abbrev qty (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) := amount (message s p xs len)

/-- Exactly the checks on the execution path before issuing the
transfer. Authority and balance fields are read from the signed bank. -/
abbrev Enter (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (b : Bundle) :=
  selected (message s p xs len) ∧ xs.length = 9 ∧
  TopUpInsuranceWire.check (slots p xs len) s = .ok () s ∧ ids s p len xs s = .ok () t ∧
  test b (qty s p len xs) t = .ok () t

def Tried (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (input : List Row) :=
  ∃ b t, input = rows b ∧ Enter s t p len xs b

theorem calledRows (rt : StartRule.Runtime) (msg : Bytes) (b : Bundle) :
    called rt msg (rows b) = if proposed rt msg b then some (request b (amount msg)) else none := by
  cases b
  simp only [called,rows,Bind.bind,guard]
  split <;> rfl

theorem calledShape {call : CashEntry.Call} (op : called rt msg input = some call) :
    ∃ b, input = rows b ∧ proposed rt msg b ∧ call = request b (amount msg) := by
  match input with
  | [g,d,m,i,y,a,v,w,k] =>
    let b : Bundle := ⟨g,d,m,i,y,a,v,w,k⟩
    change called rt msg (rows b) = some call at op
    rw [calledRows] at op
    split at op
    · next h => exact ⟨b,rfl,h,(Option.some.inj op).symm⟩
    · contradiction
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | _::_::_::_::_::_::_::_::_::_::_ => simp [called] at op

theorem entered (h : Bank s p len xs rt (rows b))
    (req : proposed rt (message s p xs len) b) :
    ∃ t, Enter s t p len xs b := by
  obtain ⟨sel,diff,hd,parent,fund,identity,ok⟩ := req
  have wire : StartInput.Input s p len xs rt (bundleRows b []) := h.wire
  have live := (prepared h sel diff hd).1
  obtain ⟨t,i⟩ := live.mpr ⟨parent,fund,identity⟩
  exact ⟨t,sel,by rw [←h.wire.count];rfl,
    (TopUpInsuranceCheck.checked (TopUpInsuranceInput.linked wire h.auth)).mpr ⟨diff,hd,rfl⟩,
    i,TopUpInsuranceCredit.limit.mpr ⟨ok,rfl⟩⟩

theorem path (h : Bank s p len xs rt (rows b)) (op : Enter s t p len xs b) :
    let q := slots p xs len
    let n := qty s p len xs
    proposed rt (message s p xs len) b ∧ Ready s t q rt b n ∧
      TopUpInsurance.entry p s = (do issue q n;tail q b n : SolanaM Unit) t := by
  have wire : StartInput.Input s p len xs rt (bundleRows b []) := h.wire
  obtain ⟨sel,nine,good,i,limit⟩ := op
  obtain ⟨diff,hd,_⟩ := (TopUpInsuranceCheck.checked (TopUpInsuranceInput.linked wire h.auth)).mp good
  obtain ⟨pass,prep⟩ := prepared h sel diff hd
  obtain ⟨parent,fund,identity⟩ := pass.mp ⟨_,i⟩
  have ready := prep t i
  have safe := (TopUpInsuranceCredit.limit.mp limit).1
  refine ⟨⟨sel,diff,hd,parent,fund,identity,safe⟩,ready,?_⟩
  have enough : 9 ≤ xs.length := by omega
  let q := slots p xs len
  have address : MarketReserves.resolve q.auth q.domain q.market q.ins q.mint s =
      .ok (resolve s q) s := rfl
  rw [TopUpInsuranceWire.decode h.wire.bank,ite_eq_left sel,ite_eq_left enough,
      TopUpInsuranceWire.parsed h.wire.bank enough,TopUpInsuranceWire.route,bind good,bind address]
  unfold ids at i
  rw [bind i,nine,ite_eq_left (by decide),TopUpInsuranceMove.read ready.images hd ready.frame,bind limit]

theorem reached (h : Bank s p len xs rt input) :
    Tried s p len xs input ↔ (called rt (message s p xs len) input).isSome = true := by
  constructor
  · rintro ⟨b,t,rfl,enter⟩
    rw [calledRows,ite_eq_left (path h enter).1];rfl
  · intro ok
    obtain ⟨_,eq⟩ := Option.isSome_iff_exists.mp ok
    obtain ⟨b,rfl,req,_⟩ := calledShape eq
    obtain ⟨t,e⟩ := entered h req
    exact ⟨b,t,rfl,e⟩

theorem staged (h : Bank s p len xs rt (rows b)) (op : Enter s t p len xs b) :
    let q := slots p xs len
    let n := qty s p len xs
    ∃ x u, Staged t u (views q) n 0 0 x ∧ Arrives u q b n x ∧
      TopUpInsurance.entry p s = (do invoke x 0 0;tail q b n : SolanaM Unit) u := by
  obtain ⟨_,ready,eq⟩ := path h op
  obtain ⟨x,u,send,_,staged,hit⟩ :=
    TopUpInsuranceToken.prepared ready.images ready.stack ready.space ready.frame (qty s p len xs)
  refine ⟨x,u,staged,hit,?_⟩
  rw [eq]
  simp only [Bind.bind,SolanaM.bind,send]

end Program.TopUpInsuranceAttempt
