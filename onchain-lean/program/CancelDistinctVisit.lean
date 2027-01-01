import CancelDistinctRecord

namespace Program.CancelDistinctVisit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasWindow (Window)
open CancelAliasMask (Original)
variable {s t u v z bank : SvmState} {ctx p len : Ptr}
variable {xs : List SerializedAccSpec} {m : Nat} {ip : Raw}
variable {r cell : Ptr} {raw : Raw} {k : Key}
open AccountView (dataPtr)
open CancelDistinctWindow (Passive localStep)
variable {l : Ptr} {rec layout : Raw}
open CancelPriorStart (finish)
variable {height : Ptr}
variable {j : Nat}
open CancelArrivalRoute (Live)
open CancelRenewVisits (mask)
open PlacementSite (site origin)
open BankReleaseMark (Mark)
open CancelArrivalInput (point)
open CancelDistinctFinish (live)
open PlacementMemberKeep (pointer)
open CancelDistinctRecord (Fixed record apart)

theorem visit (f : Fixed bank p xs r rec) (win : Window bank s p xs len ctx m)
    (hi : ctx.toNat+424 ≤ bank.stackSp.toNat) (pass : Passive xs)
    (space : 536 ≤ s.stackSp.toNat)
    (mark : Mark s (ctx+240) (site ip layout) (origin ip))
    (op : CancelMovementPlan.page ctx r s = .ok () u)
    (finish : CancelArrival.finish ctx r l u = .ok () t)
    (done : mask t ctx = true) : CancelIsolatedIndex.Original xs := by
  obtain ⟨addr,v,run,rfl⟩ := CancelMovementPlan.visited.mp op
  obtain ⟨afterRead,eff,raw,sz,bytes,high,j,ge,lt,orig,eq,im⟩ :=
    CancelDistinctPage.read hi pass win (by omega) run
  subst addr
  have height : bank.stackSp.toNat ≤ 0x400000000 := win.view.bank.low
  have top : ctx.toNat+424 ≤ 0x400000000 := by omega
  let page := dataPtr (accPtr p xs j)
  change 0x400000000 ≤ page.toNat at high
  have stay := pointer v ctx page top
  have endView := localStep afterRead hi stay
  have frame := PlacementMemberKeep.below stay afterRead.lo
  have lo := win.lo
  have level := eff.level
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have endAt : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k:=416) (by omega)
  have marked := BankReleaseMark.afterLookup mark eff lo (by omega) (ptr:=ctx+416)
    (by omega) (by omega) page
  have data : BytesAt (v.writeU64 (ctx+416) page) page raw.data :=
    FundEvent.move bytes (fun z ge _ => frame.keep z (by omega))
  have depth : 408 ≤ (v.writeU64 (ctx+416) page).stackSp.toNat := by
    change 408 ≤ v.stackSp.toNat
    omega
  have low := endView.lo
  have cell := BankReleaseMark.real (raw:=raw) marked data sz (by omega) (by omega) (by omega)
    (Venue.Tick.splitTick (origin ip) (word layout 46).toNat).1
  obtain ⟨left,right⟩ := apart f win ge lt orig (by rw [← im];exact sz)
  have ready : Live (v.writeU64 (ctx+416) page) ctx r l
      ((v.writeU64 (ctx+416) page).readU64 (l+56)) rec (point ip layout raw (accPtr p xs j)) :=
    ⟨record f endView top,cell,marked,MemBytes.readU64_writeU64_self ..,high,right,depth,left,rfl⟩
  exact live endView top f.high done ready finish

end Program.CancelDistinctVisit
