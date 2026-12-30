import LaneCashPartialBook

namespace Program.LaneCashPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashHost (clearing)
open CollectSequence (bind refused)
open GovernInput (Frame)
open BankTable (descriptor)
open BankWire (message)
open LaneCashSerial (fixedRows)
open LaneCashCurrent (Front)
open LaneCashFixed (Fixed View)
open BankObserved (initial)
open LaneCashFixedGuard (accounts)
open LaneCashRoute (openCall)
open LaneCashAuthorize (Services)
open BankDescriptor (original)
variable {s t u : SvmState} {rt : LaneCashHost.Runtime}
    {p len pid b d reg o rec layout ma pos lane : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {i n : Nat} {code : Ptr} {dom budget : Raw} {rr : Raw} {v w : SvmState}

theorem registration (ok : LaneCashMakerGuard.run o d reg ma lane pos b pid s = .ok () t) :
    s.mem reg = ABI.nonDupMarker := by
  rw [LaneCashMakerGuard.run,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,check,_⟩ := ok
  rw [LaneEndLinks.regParts,bind_ok_iff,OwnerContext.one] at check
  obtain ⟨_,header,_⟩ := check
  exact (FirmPermitHeader.marker header).1

theorem layoutMarker (ok : LaneCashFixedGuard.finish pos layout rec d pid s = .ok () t) :
    s.mem layout = ABI.nonDupMarker := by
  simp only [LaneCashFixedGuard.finish,LaneCashFixedGuard.last,bind_ok_iff,OwnerContext.one,
    requireNonDup_ok_iff] at ok
  obtain ⟨_,⟨_,⟨marker,_⟩,_⟩,_⟩ := ok
  exact marker

variable (im : BankObserved.Input s p xs len) (canon : BankAlias.Canonical xs keys)
    (lo : 9 ≤ xs.length) (room : 824 ≤ s.stackSp.toNat) (svc : Services s p len xs rt)
include im canon lo room svc

theorem fixed (ok : accounts p (OwnerPair.program p xs len) xs s = .ok () t) : Fixed xs := by
  rw [accounts,LaneCashFixedGuard.parts] at ok
  simp only [LaneCashFixedGuard.start,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,⟨w,first,dom⟩,v,maker,last⟩ := ok
  obtain ⟨d,ma,ln,ps,rr,rfl⟩ := LaneCashPartial.head first
  have fr := (BankObservationInputs.domain (by omega) dom).2
  have six : LaneEndUnique.Fixed xs := by
    intro i hi
    have mem : i < xs.length := by omega
    match i with
    | 0 =>
      cases dup : (descriptor xs 0).isDup
      · rfl
      obtain ⟨j,lt,_⟩ := (canon.repeated _ mem).mp dup
      omega
    | 1 => exact original im mem (initial _) d
    | 2 => exact original im mem fr (registration maker)
    | 3 => exact original im mem (initial _) ma
    | 4 => exact original im mem (initial _) ln
    | 5 => exact original im mem (initial _) ps
    | i+6 => omega
  obtain ⟨budget,level⟩ := LaneCashPartialBook.makerFrame
    ⟨im,lo,six,svc.program,room⟩ svc.maker fr maker
  intro i hi
  by_cases short : i < 6
  · exact six i short
  have mem : i < xs.length := by omega
  rcases (show i = 6 ∨ i = 7 ∨ i = 8 by omega) with rfl|rfl|rfl
  · exact budget
  · exact original im mem level (layoutMarker last)
  · exact original im mem (initial _) rr

theorem view (ok : accounts p (OwnerPair.program p xs len) xs s = .ok () t) :
    View s p len (OwnerPair.program p xs len) xs (clearing rt) := by
  have orig := fixed im canon lo room svc ok
  exact ⟨im,lo,orig,LaneCashPartial.keyList (s:=s) (p:=p) (i:=0) (n:=9) canon lo orig
    (by decide),svc.program,room⟩

theorem opened :
    (∃ code t, openCall p len xs s = .err code t ∧ traceOf t = traceOf s) ∨
    (∃ t, openCall p len xs s = .ok () t ∧ Frame s t 824 ∧ Fixed xs ∧
      Front (clearing rt) (fixedRows s p xs) (message s p xs len)) := by
  rcases LaneCashRoute.selected im with ⟨ok,hit⟩|⟨code,err,_⟩
  · rw [openCall,bind ok]
    cases check : accounts p (OwnerPair.program p xs len) xs s with
    | err code t =>
      have tr := LaneCashQuiet.guards p (OwnerPair.program p xs len) xs s
      rw [check] at tr
      exact Or.inl ⟨code,t,refused check _,tr⟩
    | ok val t =>
      cases val
      have v := view im canon lo room svc check
      have spec := LaneCashFixedGuard.spec v svc.lookup svc.passive svc.maker
      have frame := spec.frame t check
      rw [bind check,LaneCashRoute.directed im frame hit]
      split
      · next sig => exact Or.inr ⟨t,rfl,frame,v.fixed,sig,spec.iff.mp ⟨t,check⟩⟩
      · exact Or.inl ⟨_,t,rfl,frame.trace⟩
  · exact Or.inl ⟨code,s,by rw [openCall,refused err],rfl⟩

end Program.LaneCashPrefix
